# Boot loader, boot splash (Plymouth) and Secure Boot (shim + a key you enroll once).
# shellcheck shell=bash disable=SC2034

SB_PLAN=skip
SHIM_DIR=""

# Reads one byte of a UEFI variable: 1, 0, or "unknown".
efivar_flag() {
    local file=/sys/firmware/efi/efivars/$1-8be4df61-93ca-11d2-aa0d-00e098032b8c
    if [[ -r $file ]]; then od -An -t u1 -j4 -N1 "$file" | tr -d ' '; else echo unknown; fi
}

# shim boots Arch with Secure Boot on. Without it, GRUB is not signed by anyone trusted.
ask_secure_boot() {
    local enforced
    enforced=$(efivar_flag SecureBoot)
    SB_PLAN=skip
    if [[ $enforced == unknown ]]; then
        echo "Secure Boot state could not be read. Secure Boot will not be set up."
    elif [[ $enforced == 1 ]]; then
        SB_PLAN=shim
        echo "Secure Boot is on. Arch will start through shim, and on the first boot you enroll"
        echo "a key once (a blue screen asks for your account password)."
        echo "If shim does not start, the firmware needs 'Microsoft 3rd party UEFI CA' enabled."
    elif ask_yes_no secure_boot "Secure Boot is off. Set it up now, for when you turn it on later?" no; then
        SB_PLAN=shim
    fi
}

# Copies shim and its key manager from an ESP dir into $SHIM_DIR, under the names shim expects.
take_shim_from() {
    local dir=$1 shim mm
    for shim in shimx64.efi shim.efi; do
        [[ -f $dir/$shim ]] || continue
        for mm in mmx64.efi MokManager.efi; do
            [[ -f $dir/$mm ]] || continue
            cp "$dir/$shim" "$SHIM_DIR/shimx64.efi"
            cp "$dir/$mm" "$SHIM_DIR/mmx64.efi"
            return 0
        done
    done
    return 1
}

# Without dnf: one known build of Fedora's package, checked against the checksum it had when pinned.
SHIM_RPM=https://kojipkgs.fedoraproject.org/packages/shim/16.1/7/x86_64/shim-x64-16.1-7.x86_64.rpm
SHIM_SHA256=0a119f3488e5da27ca55c1864ee8e131afa5ecf27689385ba09b805eb00dd608

# Unpacks Fedora's shim-x64 package into folder $1.
fetch_fedora_shim() {
    if command -v dnf >/dev/null; then
        dnf download --destdir "$1" shim-x64 >/dev/null
        (cd "$1" && rpm2cpio ./shim-x64-*.rpm | cpio -idm --quiet)
        return
    fi
    curl -fsSL --retry 5 -o "$1/shim.rpm" "$SHIM_RPM" || die "Could not download Fedora's shim."
    echo "$SHIM_SHA256  $1/shim.rpm" | sha256sum -c --quiet || die "Fedora's shim does not match its checksum."
    bsdtar -xf "$1/shim.rpm" -C "$1"
}

# Reuses a shim already on any EFI partition (for example openSUSE's); else Fedora's.
collect_shim() {
    local dev dir rpmdir
    [[ $SB_PLAN == shim ]] || return 0
    SHIM_DIR=$WORK/shim
    mkdir -p "$SHIM_DIR" "$WORK/shimesp"
    while read -r dev; do
        [[ $(probe PART_ENTRY_TYPE "$dev") == "$ESP_GUID" ]] || continue
        mount -o ro "$dev" "$WORK/shimesp" 2>/dev/null || continue
        for dir in "$WORK"/shimesp/EFI/*/; do
            if take_shim_from "${dir%/}"; then break; fi
        done
        umount "$WORK/shimesp"
        [[ ! -f $SHIM_DIR/shimx64.efi ]] || { echo "Reusing the shim found on $dev."; return 0; }
    done < <(list_parts)
    echo "No shim found on this computer. Getting Fedora's signed shim."
    echo "(Microsoft revoked some older shims in 2026; a current one is used.)"
    rpmdir=$WORK/shimrpm
    mkdir -p "$rpmdir"
    fetch_fedora_shim "$rpmdir"
    # Newer Fedora keeps the real files under /usr/lib/efi/shim/<version>; the /boot/efi copies
    # are filled in by a package script, so they may be missing from the unpacked rpm.
    for dir in "$rpmdir"/usr/lib/efi/shim/*/EFI/fedora "$rpmdir/boot/efi/EFI/fedora"; do
        if [[ -d $dir ]] && take_shim_from "$dir"; then return 0; fi
    done
    die "Could not get a signed shim for Secure Boot."
}

# Makes the signing key, installs shim, the signing script and its hook, and schedules the
# key enrollment (shim shows a screen on the next boot).
setup_shim() {
    local esp_dir=$TARGET/boot/efi/EFI/Arch name part disk
    install -d "$esp_dir" "$TARGET/etc/secure-boot" "$TARGET/etc/pacman.d/hooks"
    install -m 644 "$SHIM_DIR/shimx64.efi" "$esp_dir/shimx64.efi"
    install -m 644 "$SHIM_DIR/mmx64.efi" "$esp_dir/mmx64.efi"
    install -m 644 "$SHIM_DIR/mmx64.efi" "$esp_dir/MokManager.efi"
    openssl req -new -x509 -nodes -sha256 -newkey rsa:2048 -days 9999 -subj "/CN=Arch Linux Secure Boot key/" \
        -keyout "$TARGET/etc/secure-boot/mok.key.pem" -out "$TARGET/etc/secure-boot/mok.crt.pem" 2>/dev/null
    chmod 600 "$TARGET/etc/secure-boot/mok.key.pem"
    openssl x509 -outform DER -in "$TARGET/etc/secure-boot/mok.crt.pem" -out "$TARGET/etc/secure-boot/mok.crt.der"
    # DKMS signs the modules it builds with the same key, so they load with Secure Boot on.
    install -d "$TARGET/etc/dkms/framework.conf.d"
    printf '%s\n' 'mok_signing_key="/etc/secure-boot/mok.key.pem"' 'mok_certificate="/etc/secure-boot/mok.crt.pem"' \
        > "$TARGET/etc/dkms/framework.conf.d/10-arch-installer.conf"
    install -m 755 "$HERE/lib/sign-boot.sh" "$TARGET/usr/local/sbin/arch-sign-boot"
    cat > "$TARGET/etc/pacman.d/hooks/99-sign-boot.hook" <<'HOOK'
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = linux
Target = linux-lts
Target = linux-zen
Target = grub

[Action]
Description = Signing the kernel and GRUB for Secure Boot
When = PostTransaction
Exec = /usr/local/sbin/arch-sign-boot
Depends = sbsigntools
Depends = grub
HOOK
    arch-chroot "$TARGET" /usr/local/sbin/arch-sign-boot
    # Your account password is the one-time password for the enrollment screen.
    printf '%s\n' "$PASS_HASH" > "$TARGET/root/.mok-hash"
    chmod 600 "$TARGET/root/.mok-hash"
    arch-chroot "$TARGET" mokutil --import /etc/secure-boot/mok.crt.der --hash-file /root/.mok-hash
    rm -f "$TARGET/root/.mok-hash"
    name=$(basename "$ESP")
    part=$(cat "/sys/class/block/$name/partition")
    disk=/dev/$(lsblk -dno PKNAME "$ESP")
    efibootmgr -c -d "$disk" -p "$part" -L Arch -l '\EFI\Arch\shimx64.efi' >/dev/null
}

# A boot splash that starts in the initramfs, and a quiet, hidden boot menu.
setup_plymouth() {
    local hooks='base udev plymouth autodetect microcode modconf kms keyboard keymap consolefont block filesystems fsck grub-btrfs-overlayfs'
    # A portable drive needs the drivers and microcode of any PC, not only the building one's:
    # what comes before autodetect is not trimmed to this computer.
    if portable; then
        hooks='base udev plymouth microcode block keyboard keymap kms autodetect modconf consolefont filesystems fsck grub-btrfs-overlayfs'
    fi
    install -d "$TARGET/etc/mkinitcpio.conf.d"
    echo "HOOKS=($hooks)" > "$TARGET/etc/mkinitcpio.conf.d/arch-installer.conf"
    arch-chroot "$TARGET" plymouth-set-default-theme bgrt
    cat >> "$TARGET/etc/default/grub" <<'GRUB'
GRUB_CMDLINE_LINUX_DEFAULT="quiet splash loglevel=3"
GRUB_TIMEOUT_STYLE=hidden
GRUB_TIMEOUT=2
GRUB_GFXPAYLOAD_LINUX=keep
GRUB
}

setup_boot() {
    local entry grub_args=(--target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=Arch)
    # The old ESP was formatted, so drop openSUSE's dead firmware entries, and the "Arch" entry
    # of an earlier run (it names a partition that no longer exists, and would be tried first).
    for entry in $(efibootmgr | sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\)\*\? *\(opensuse.*\|Arch\(\t.*\)\?\)$/\1/Ip'); do
        efibootmgr -b "$entry" -B >/dev/null
    done
    mkdir -p "$TARGET/boot/grub"
    arch-chroot "$TARGET" grub-mkconfig -o /boot/grub/grub.cfg.new
    mv "$TARGET/boot/grub/grub.cfg.new" "$TARGET/boot/grub/grub.cfg"
    if [[ $SB_PLAN == shim ]]; then
        arch-chroot "$TARGET" grub-install "${grub_args[@]}" --no-nvram
        if ! setup_shim; then
            echo "Warning: Secure Boot setup failed, so Arch will boot with Secure Boot off."
            SB_PLAN=failed
        fi
    fi
    if [[ $SB_PLAN != shim ]]; then arch-chroot "$TARGET" grub-install "${grub_args[@]}"; fi
    arch-chroot "$TARGET" systemctl enable grub-btrfsd
}
