# What differs between live systems: finding the disk they run from, getting the tools, and,
# on one that is neither Fedora nor Arch, running the installer inside Arch's bootstrap image.
# shellcheck shell=bash disable=SC2034

BOOTSTRAP_URL=https://geo.mirror.pkgbuild.com/iso/latest/archlinux-bootstrap-x86_64.tar.zst
# The checksum comes from archlinux.org itself, not from the mirror that serves the image.
BOOTSTRAP_SUMS=https://archlinux.org/iso/latest/sha256sums.txt
BOOTSTRAP_ROOT=/var/tmp/arch-installer-root
# Seen at the same paths inside the bootstrap image as outside it.
BOOTSTRAP_BINDS=(/dev /proc /sys /run /tmp /mnt /media /home /root)

# fedora, arch or other. RHEL and its kin have dnf but no pacman, so they count as other.
live_family() {
    local id
    id=$(. /etc/os-release 2>/dev/null && echo "${ID:-}") || id=""
    case $id in
        fedora | nobara) echo fedora ;;
        arch) echo arch ;;
        *) echo other ;;
    esac
}

# Prints the whole disks under device $1.
disks_under() { lsblk -nslpo NAME,TYPE "$1" 2>/dev/null | awk '$2 == "disk" {print $1}'; }

# Sets LIVE_DISKS, the disks this live system runs from, which are never offered, HOST_MOUNTED,
# every device that is in use, and HOST_CLAIMED, what its swap and fstab name. Both are read before entering the bootstrap image,
# where mounts outside it cannot be seen.
find_live_system() {
    local dir src back
    [[ -z ${ARCH_INSTALLER_ROOT:-} ]] || return 0
    LIVE_DISKS="" HOST_MOUNTED="" HOST_CLAIMED=""
    for dir in / /run/initramfs/live /run/live/medium /run/archiso/bootmnt /cdrom /isodevice; do
        src=$(findmnt -no SOURCE --mountpoint "$dir" 2>/dev/null) || continue
        src=${src%%\[*}
        # An ISO file on a stick is read through a loop device.
        if [[ $src == /dev/loop* ]]; then
            back=$(losetup -nO BACK-FILE "$src" 2>/dev/null) || continue
            src=$(findmnt -no SOURCE --target "$back" 2>/dev/null) || continue
            src=${src%%\[*}
        fi
        [[ $src == /dev/* ]] || continue
        LIVE_DISKS+=" $(disks_under "$src" | tr '\n' ' ')"
    done
    # A live system copied to RAM (the Arch ISO does that by itself) has nothing mounted from its
    # stick, so USB and removable disks holding an ISO image are hidden as well.
    while read -r src; do
        if lsblk -nro FSTYPE "$src" | grep -qx iso9660; then LIVE_DISKS+=" $src"; fi
    done < <(lsblk -dpno NAME,TYPE,RM,TRAN | awk '$2 == "disk" && ($3 == 1 || $4 == "usb") {print $1}')
    while read -r src; do
        HOST_MOUNTED+=" $(lsblk -nslpo NAME "$src" 2>/dev/null | tr '\n' ' ')"
    done < <(findmnt -rno SOURCE | sed 's/\[.*//' | grep '^/dev/' | sort -u)
    while read -r src; do
        # fstab names devices by UUID, LABEL and the like; one that is absent cannot be erased.
        if [[ $src == *=* ]]; then src=$(findfs "$src" 2>/dev/null) || continue; fi
        [[ $src == /dev/* ]] || continue
        HOST_CLAIMED+=" $(readlink -f "$src")"
    done < <(awk '$1 !~ /^#/ && NF > 2 {print $1}' /etc/fstab 2>/dev/null; awk 'NR > 1 {print $1}' /proc/swaps)
}

needs_bootstrap() {
    [[ -z ${ARCH_INSTALLER_ROOT:-} ]] || return 1
    [[ ${ARCH_INSTALLER_BOOTSTRAP:-} == yes || $(live_family) == other ]]
}

# download URL FILE, with whichever downloader this live system has.
download() {
    if command -v curl >/dev/null; then
        curl -fsSL --retry 5 --retry-delay 3 -o "$2" "$1"
    else
        wget -q --tries=5 -O "$2" "$1"
    fi
}

# Makes a folder of this system visible inside the image at the same path. rslave: unmounting
# the image can then never unmount anything out here.
bind_into_image() {
    mkdir -p "$BOOTSTRAP_ROOT$1"
    mount --rbind "$1" "$BOOTSTRAP_ROOT$1"
    mount --make-rslave "$BOOTSTRAP_ROOT$1"
}

# Binds folder $1 too, unless it is visible already or would cover the image's own system.
bind_folder() {
    local bound
    for bound in "${BOOTSTRAP_BINDS[@]}"; do
        [[ $1 != "$bound" && $1 != "$bound"/* ]] || return 0
    done
    case $1 in
        / | /usr* | /etc* | /bin* | /sbin* | /lib* | /boot* | /var)
            die "On this live system, put the installer and its files in your home folder or /tmp, not in $1." ;;
    esac
    bind_into_image "$1"
}

unpack_bootstrap() {
    local tar=$BOOTSTRAP_ROOT/bootstrap.tar.zst want
    echo "This live system is neither Fedora nor Arch, so the installer runs inside Arch's"
    echo "bootstrap image (about 130 MB to download, held in memory)."
    download "$BOOTSTRAP_URL" "$tar" || die "Could not download the Arch bootstrap image."
    download "$BOOTSTRAP_SUMS" "$BOOTSTRAP_ROOT/sums" || die "Could not get its checksum from archlinux.org."
    want=$(awk '$2 == "archlinux-bootstrap-x86_64.tar.zst" {print $1}' "$BOOTSTRAP_ROOT/sums")
    [[ -n $want && $(sha256sum "$tar" | cut -d' ' -f1) == "$want" ]] \
        || die "The bootstrap image does not match the checksum on archlinux.org. Run the script again."
    tar -I zstd -xf "$tar" -C "$BOOTSTRAP_ROOT" --strip-components=1 --numeric-owner --warning=no-unknown-keyword \
        || die "Could not unpack the bootstrap image (too little memory?)."
    rm -f "$tar" "$BOOTSTRAP_ROOT/sums"
}

# run_in_bootstrap FOLDER_WITH_A_NEEDED_FILE... -- ARGS: runs arch-install.sh ARGS in the image.
run_in_bootstrap() {
    local tool dir enter folders=() status=0
    [[ $(uname -m) == x86_64 ]] || die "Arch Linux needs an x86_64 computer."
    for tool in mount chroot findmnt sha256sum tar zstd; do
        command -v "$tool" >/dev/null || die "This live system has no $tool."
    done
    command -v curl >/dev/null || command -v wget >/dev/null || die "This live system has neither curl nor wget."
    while (($#)) && [[ $1 != -- ]]; do
        folders+=("$1")
        shift
    done
    shift
    # Found now: the PATH given to the image would not have /usr/sbin, where some keep it.
    enter=$(command -v chroot)
    umount -R "$BOOTSTRAP_ROOT" 2>/dev/null || true
    mkdir -p "$BOOTSTRAP_ROOT"
    mount -t tmpfs -o size=4G,mode=0755 arch-installer "$BOOTSTRAP_ROOT"
    unpack_bootstrap
    for dir in "${BOOTSTRAP_BINDS[@]}"; do
        if [[ -d $dir ]]; then bind_into_image "$dir"; fi
    done
    for dir in "$HERE" "${folders[@]}"; do bind_folder "$dir"; done
    if [[ -d /etc/NetworkManager ]]; then bind_into_image /etc/NetworkManager; fi
    cp -L /etc/resolv.conf "$BOOTSTRAP_ROOT/etc/resolv.conf"
    # What only the live system itself can tell. netplan (Ubuntu) keeps connections under /run.
    if ! compgen -G "$LIVE_NET/*.nmconnection" >/dev/null; then LIVE_NET=/run/NetworkManager/system-connections; fi
    LIVE_TZ=$(timedatectl show -p Timezone --value 2>/dev/null) || LIVE_TZ=""
    rm -f /tmp/arch-installer.reboot
    # The image is never removed with rm: your folders are mounted inside it.
    # shellcheck disable=SC2016 # the shell inside the image expands $1 and $@
    ARCH_INSTALLER_ROOT=$BOOTSTRAP_ROOT INHIBITED=1 LIVE_DISKS=$LIVE_DISKS HOST_MOUNTED=$HOST_MOUNTED HOST_CLAIMED=$HOST_CLAIMED \
        LIVE_NET=$LIVE_NET LIVE_TZ=$LIVE_TZ LANG=C.UTF-8 LC_ALL=C.UTF-8 HOME=/root \
        PATH=/usr/local/sbin:/usr/local/bin:/usr/bin \
        "$enter" "$BOOTSTRAP_ROOT" /usr/bin/bash -c 'cd "$1" 2>/dev/null || cd /; shift; exec /usr/bin/bash "$@"' \
        _ "$PWD" "$HERE/arch-install.sh" "$@" || status=$?
    umount -R "$BOOTSTRAP_ROOT" 2>/dev/null || umount -R -l "$BOOTSTRAP_ROOT" || true
    if [[ -e /tmp/arch-installer.reboot ]]; then
        rm -f /tmp/arch-installer.reboot
        systemctl reboot || reboot
    fi
    return "$status"
}

# A fresh bootstrap image has no mirror, no keys and only the base system.
setup_bootstrap_pacman() {
    # shellcheck disable=SC2016 # pacman expands $repo and $arch
    echo 'Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch' > /etc/pacman.d/mirrorlist
    # pacman's download sandbox needs a kernel feature that not every live system has.
    sed -i 's/^\[options\]$/[options]\nDisableSandbox/' /etc/pacman.conf
    pacman-key --init
    pacman-key --populate archlinux
}

# The installer on a portable drive: that system persists, so it is never left half upgraded.
# A new kernel cannot load modules for the old one still running, so a restart comes first.
upgrade_portable_host() {
    pacman -Syu --needed --noconfirm "$@"
    [[ -d /usr/lib/modules/$(uname -r) ]] \
        || die "The kernel was updated. Restart, then run the installer again. No disk was touched."
}

# Making a portable drive leaves the building computer alone: nothing is synced or upgraded,
# and it is asked before anything is installed.
install_missing_tools() {
    local tool missing=()
    for tool in pacstrap arch-chroot sgdisk mkfs.btrfs mkfs.fat btrfs openssl partprobe; do
        command -v "$tool" >/dev/null || missing+=("$tool")
    done
    [[ -f /usr/share/pacman/keyrings/archlinux.gpg ]] || missing+=(archlinux-keyring)
    ((${#missing[@]})) || return 0
    echo "Missing on this computer: ${missing[*]}"
    ask_yes_no install_tools "Install what is missing on this computer?" || die "Cancelled. Nothing was changed."
    if [[ $(live_family) == arch ]]; then
        pacman -S --needed --noconfirm arch-install-scripts gptfdisk btrfs-progs dosfstools openssl parted archlinux-keyring \
            || die "Could not install them. Update this computer first (pacman -Syu), then run this again."
    else
        dnf install -y pacman arch-install-scripts archlinux-keyring gdisk btrfs-progs dosfstools openssl parted
    fi
}

install_live_tools() {
    local tools=(arch-install-scripts gptfdisk btrfs-progs dosfstools e2fsprogs xfsprogs efibootmgr openssl)
    if [[ -n ${ARCH_INSTALLER_ROOT:-} ]]; then
        setup_bootstrap_pacman
        pacman -Syu --needed --noconfirm "${tools[@]}" parted libarchive iw
    elif [[ -f ${PORTABLE_MARKER:-/etc/arch-installer/portable} ]]; then
        upgrade_portable_host "${tools[@]}" parted libarchive
    elif portable; then
        install_missing_tools
    elif [[ $(live_family) == arch ]]; then
        pacman -Sy --needed --noconfirm archlinux-keyring
        pacman -S --needed --noconfirm "${tools[@]}" parted libarchive
    else
        dnf install -y pacman arch-install-scripts archlinux-keyring gdisk \
            btrfs-progs dosfstools e2fsprogs xfsprogs efibootmgr openssl
    fi
}
