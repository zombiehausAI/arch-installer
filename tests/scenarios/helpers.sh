# Shared by every scenario, sourced inside the VM. Not run on the host.
# shellcheck shell=bash disable=SC2154

CHECK=/mnt/check

# check "what" command...   fails the scenario if the command fails
check() {
    local what=$1
    shift
    if "$@" >/dev/null 2>&1; then echo "  ok   $what"; else echo "  FAIL $what"; fail "$what"; fi
}

part() { echo "$1-part$2"; }

# Mounts the new system (its default subvolume) at $CHECK, with the ESP under /boot/efi.
mount_new() {
    local sys=$1 esp=$2 dev type opts
    mkdir -p "$CHECK"
    mountpoint -q "$CHECK" && umount -R "$CHECK"
    mount "$sys" "$CHECK" || fail "mount $sys"
    if [[ -n $esp ]]; then mount "$esp" "$CHECK/boot/efi" || fail "mount $esp"; fi
    # The system's own subvolumes (var, usr/local, ...) the way its fstab mounts them.
    local sub target
    while read -r sub target; do
        mkdir -p "$CHECK$target"
        mount -o "subvol=$sub" "$sys" "$CHECK$target" || fail "mount $sub"
    done < <(awk '$3 == "btrfs" && $2 != "/home" && match($4, /(^|,)subvol=\/@\/[^,]*/) {
        v = substr($4, RSTART, RLENGTH); sub(/^.*subvol=/, "", v); print v, $2}' "$CHECK/etc/fstab")
    # /home exactly as the new fstab mounts it (a subvolume, or a separate partition).
    local line
    line=$(awk '$2 == "/home" {print $1, $3, $4}' "$CHECK/etc/fstab")
    if [[ -n $line ]]; then
        read -r dev type opts <<< "$line"
        mount -t "$type" -o "$opts" "$dev" "$CHECK/home" || fail "mount /home ($line)"
    fi
}

unmount_new() { umount -R "$CHECK" 2>/dev/null || true; }

# The checks every finished install must pass.
verify_base_system() {
    local user=$1
    check "kernel installed" test -f "$CHECK/boot/vmlinuz-linux"
    check "GRUB menu written" test -s "$CHECK/boot/grub/grub.cfg"
    check "fstab has the ESP" grep -q '/boot/efi' "$CHECK/etc/fstab"
    check "user exists" grep -q "^$user:" "$CHECK/etc/passwd"
    check "user's home folder exists" test -d "$CHECK/home/$user"
    check "root login is locked" grep -q '^root:!' "$CHECK/etc/shadow"
    check "NetworkManager enabled" test -L "$CHECK/etc/systemd/system/multi-user.target.wants/NetworkManager.service"
    check "snapper root config" test -f "$CHECK/etc/snapper/configs/root"
    check "helper scripts installed" test -x "$CHECK/usr/local/sbin/arch-doctor"
    check "Gentoo colors installed" test -f "$CHECK/etc/profile.d/gentoo-colors.sh"
    check "sshd enabled" test -L "$CHECK/etc/systemd/system/multi-user.target.wants/sshd.service"
    check "no root login over ssh" grep -q 'PermitRootLogin no' "$CHECK/etc/ssh/sshd_config.d/10-arch-installer.conf"
    check "firewall enabled" grep -q '^ENABLED=yes' "$CHECK/etc/ufw/ufw.conf"
    check "firewall ssh rule queued for first boot" test -L "$CHECK/etc/systemd/system/multi-user.target.wants/arch-firewall-ssh.service"
    check "libvirt enabled" test -L "$CHECK/etc/systemd/system/multi-user.target.wants/libvirtd.service"
    check "QEMU installed" test -x "$CHECK/usr/bin/qemu-system-x86_64"
    check "user is in the kvm and libvirt groups" bash -c "grep -E '^(kvm|libvirt):' $CHECK/etc/group | grep -c $1 | grep -qx 2"
    check "hardware clock is local time" grep -qx LOCAL "$CHECK/etc/adjtime"
    check "boot entry exists" grep -q 'Arch' < <(boot_entries)
}

# Not every live system has efibootmgr or arch-chroot (Debian's has neither).
boot_entries() {
    if command -v efibootmgr >/dev/null; then efibootmgr; else cat /sys/firmware/efi/efivars/Boot[0-9]* | tr -d '\0'; fi
}

in_new() {
    if command -v arch-chroot >/dev/null; then arch-chroot "$CHECK" "$@"; return; fi
    local dir
    for dir in dev proc sys; do
        mountpoint -q "$CHECK/$dir" || { mount --rbind "/$dir" "$CHECK/$dir" && mount --make-rslave "$CHECK/$dir"; }
    done
    local enter
    enter=$(command -v chroot)
    PATH=/usr/local/sbin:/usr/local/bin:/usr/bin "$enter" "$CHECK" "$@"
}

# Lets the installed system be driven over the VM's serial port: kernel and GRUB output on
# ttyS0 and a login prompt there. For tests only; the installer itself never does this.
enable_test_console() {
    local cfg=$CHECK/etc/default/grub
    sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="/&console=ttyS0,115200 /' "$cfg"
    printf '%s\n' 'GRUB_TERMINAL="serial console"' 'GRUB_SERIAL_COMMAND="serial --speed=115200"' \
        'GRUB_TIMEOUT=2' 'GRUB_TIMEOUT_STYLE=menu' >> "$cfg"
    in_new grub-mkconfig -o /boot/grub/grub.cfg >/root/mkconfig.log 2>&1 || { tail -15 /root/mkconfig.log; fail "grub-mkconfig for the test console"; }
    in_new systemctl enable serial-getty@ttyS0.service >/dev/null 2>&1
}

# ---- building old systems for the scenarios (run in setup.sh, before the installer) ----

# On the live system: dnf on Fedora, pacman on a portable drive (where gdisk is gptfdisk).
need_pkg() {
    if command -v dnf >/dev/null; then dnf install -y -q "$@"; else pacman -S --needed --noconfirm "$@"; fi >/dev/null 2>&1
}
need_tools() {
    local gdisk=gdisk
    command -v dnf >/dev/null || gdisk=gptfdisk
    need_pkg "$gdisk" btrfs-progs dosfstools e2fsprogs xfsprogs || true
}

# GPT with an ESP (p1, vfat), swap (p2, 2G) and p3 for the rest. Nothing is mounted.
make_base_disk() {
    local d=$1
    sgdisk -Z "$d" >/dev/null
    sgdisk -n1:0:+512M -t1:ef00 -n2:0:+2G -t2:8200 -n3:0:0 -t3:8300 "$d" >/dev/null
    partprobe "$d"
    udevadm settle
    mkfs.fat -F32 "$(part "$d" 1)" >/dev/null
    mkswap "$(part "$d" 2)" >/dev/null
}

# fake_system ROOT NAME: enough of a Linux system for the installer to recognize it.
fake_system() {
    mkdir -p "$1/etc" "$1/usr/bin" "$1/var" "$1/boot" "$1/root"
    printf 'NAME="%s"\nPRETTY_NAME="%s"\nID=fake\n' "$2" "$2" > "$1/etc/os-release"
    echo "# fake" > "$1/etc/fstab"
    echo "old data" > "$1/var/old-data"
    head -c 20M /dev/urandom > "$1/var/blob"
}

# A user's home folder with a marker file, in directory $1 (uid 1000).
make_marker_home() {
    mkdir -p "$1/tester"
    echo precious > "$1/tester/MARKER"
    chown -R 1000:1000 "$1/tester"
}
