# A portable drive: a full Arch system on a USB drive that boots on other PCs. The computer
# that builds it is not changed: no firmware entries, clock, mirror list or package upgrade.
# shellcheck shell=bash disable=SC2034

NVIDIA_OFF=module_blacklist=nvidia,nvidia_drm,nvidia_modeset,nvidia_uvm
PORTABLE_SHARE=/usr/local/share/arch-installer

ask_portable() {
    if ! portable && ask_yes_no portable "Make a portable drive (a USB drive that runs Arch on other PCs) instead of installing here?" no; then
        PORTABLE=yes
    fi
}

portable_warnings() {
    echo
    echo "Secure Boot stays off on a portable drive: turn it off in the firmware of every PC you"
    echo "start it on. On a Windows PC with BitLocker that can make Windows ask for its recovery"
    echo "key, and without the key the Windows drive stays locked. Have it before you turn it off."
    echo "The drive is not encrypted: whoever holds it can read your files and saved Wi-Fi"
    echo "passwords. Keeping it safe is up to you."
}

ask_portable_desktop() {
    # The last choice is the console; a portable drive always has a desktop.
    DESKTOPS=("${DESKTOPS[@]:0:${#DESKTOPS[@]}-1}")
    if answered desktop || [[ $UNATTENDED == no ]]; then ask_desktop; fi
}

confirm_portable() {
    approve "Make the drive now?" print_portable_plan || die "Cancelled. Nothing was changed."
}

print_portable_plan() {
    echo "================ PLAN ================"
    echo "PORTABLE DRIVE. ERASED completely: $(describe_drive "$DISK")"
    echo "Nothing else on this computer is changed."
    if [[ $BACKUP_ON == yes ]]; then echo "BACKUP: a tar of ${ERASED_DEVS[*]} is saved in $BACKUP_PATH first."; fi
    echo "User: $USER_NAME    Hostname: $HOST_NAME    Timezone: $TIMEZONE"
    echo "Desktop: $DESKTOP    Snapshots of /home: $HOME_SNAPSHOTS    Arch Control app: $INSTALL_UI"
    apps_plan_line
    bundle_plan_line
    portable_warnings
}

partition_portable() {
    local sep=""
    check_portable_drive
    wipefs -af "$DISK"
    sgdisk --zap-all "$DISK"
    sgdisk -n1:0:+1G -t1:ef00 -n2:0:0 -t2:8300 "$DISK"
    partprobe "$DISK"
    udevadm settle
    [[ $DISK =~ [0-9]$ ]] && sep=p
    ESP=${DISK}${sep}1 SWAP="" SYSTEM=${DISK}${sep}2
    wipefs -af "$ESP" "$SYSTEM"
    mkfs.btrfs -f "$SYSTEM"
    SHARED=yes HOMEPART=$SYSTEM
    HOME_UUID=$(probe UUID "$SYSTEM")
    mount -o subvolid=5 "$SYSTEM" "$HOMETOP"
    btrfs subvolume create "$HOMETOP/@home"
    umount "$HOMETOP"
}

# The whole flow, in place of the questions and steps of an install on this computer.
portable_install() {
    BTRFS_MOUNT=noatime,compress=zstd HOME_COMPRESS=zstd NET_DEFAULT=no HOST_NAME=archportable
    if [[ $REPAIR == yes ]]; then
        portable_repair
        return
    fi
    plan_portable_drive
    ask_username
    ask_password
    ask_hostname
    ask_timezone
    ask_network
    ask_portable_desktop
    ask_apps
    # Always, whatever this PC has: the drive meets other graphics cards.
    has_app nvidia || APPS=${APPS:+$APPS,}nvidia
    ask_ui
    ask_home_snapshots
    ask_bundle
    # An old Linux on this drive gets the same tar offer as on any erased disk.
    ONLY_DISK=$DISK
    find_homes
    ONLY_DISK=""
    ask_backup
    confirm_portable
    check_portable_drive
    backup_old_system
    partition_portable
    build_system
    install_packages
    configure_system
    finish
}

# What only the portable system gets. Runs before the initramfs is built.
setup_portable_files() {
    local share=$TARGET$PORTABLE_SHARE item
    # nvidia-utils blacklists nouveau. An empty file of the same name takes that back, so that
    # the boot menu alone decides which driver loads.
    install -d "$TARGET/etc/modprobe.d" "$TARGET/etc/tmpfiles.d" "$TARGET/etc/arch-installer" "$share"
    : > "$TARGET/etc/modprobe.d/nvidia-utils.conf"
    printf '%s\n' '[zram0]' 'zram-size = min(ram / 2, 8192)' 'compression-algorithm = zstd' \
        'swap-priority = 100' > "$TARGET/etc/systemd/zram-generator.conf"
    echo 'w /sys/module/zswap/parameters/enabled - - - - N' > "$TARGET/etc/tmpfiles.d/arch-zram.conf"
    # How a later rebuild and the installer running from this drive recognize it.
    printf '%s\n' "version=$(tr -d '[:space:]' < "$HERE/VERSION")" "created=$(date -Is)" > "$TARGET/etc/arch-installer/portable"
    for item in arch-install.sh arch-install.conf.example defaults.conf lib docs VERSION; do
        if [[ -e $HERE/$item ]]; then cp -R "$HERE/$item" "$share/"; fi
    done
    printf '%s\n' '#!/bin/sh' '# The Arch installer carried on this drive. It asks for your password.' \
        "exec bash $PORTABLE_SHARE/arch-install.sh \"\$@\"" > "$TARGET/usr/local/bin/arch-installer"
    chmod 755 "$TARGET/usr/local/bin/arch-installer"
    add_installer_menu_entry
}

# "Arch Installer" in the drive's app menu: the installer in its window. Arch Control has the
# window already. Without it, a terminal is needed for what is said while it is fetched.
add_installer_menu_entry() {
    local terminal=true
    [[ $DESKTOP != None* ]] || return 0
    if [[ $INSTALL_UI == yes ]]; then terminal=false; fi
    printf '%s\n' '#!/bin/sh' 'arch-installer --gui && exit 0' \
        'if [ -t 0 ]; then printf "\nPress Enter to close."; read -r _' \
        'else notify-send "Arch Installer" "It did not start. To see why, run in a terminal: arch-installer --gui"; fi' \
        > "$TARGET/usr/local/bin/arch-installer-window"
    chmod 755 "$TARGET/usr/local/bin/arch-installer-window"
    install -d "$TARGET/usr/local/share/applications"
    printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=Arch Installer' \
        'Comment=Install Arch Linux on this PC, or make another portable drive' \
        'Exec=/usr/local/bin/arch-installer-window' 'Icon=system-software-install' 'Categories=System;' \
        "Terminal=$terminal" > "$TARGET/usr/local/share/applications/arch-installer.desktop"
}

# GRUB at the removable path, with no firmware entry, and a menu that picks the graphics driver.
setup_portable_boot() {
    install -m 755 "$HERE/lib/portable-grub.sh" "$TARGET/etc/grub.d/09_arch-portable"
    # The other entries GRUB makes (advanced, snapshots) get the same driver as the default one.
    printf '%s\n' "GRUB_CMDLINE_LINUX_DEFAULT=\"quiet splash loglevel=3 $NVIDIA_OFF\"" \
        'GRUB_TIMEOUT_STYLE=menu' 'GRUB_TIMEOUT=5' >> "$TARGET/etc/default/grub"
    mkdir -p "$TARGET/boot/grub"
    arch-chroot "$TARGET" grub-mkconfig -o /boot/grub/grub.cfg
    arch-chroot "$TARGET" grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable --no-nvram
    arch-chroot "$TARGET" systemctl enable grub-btrfsd
}

# Unmounts whatever else of the drive is mounted, such as by the desktop. Fails if any stays.
unmount_drive() {
    local part at
    while read -r part; do
        while read -r at; do
            umount "$(printf '%b' "$at")" 2>/dev/null || true
        done < <(findmnt -rn -S "$part" -o TARGET)
    done < <(lsblk -lnpo NAME "$DISK")
    [[ -z $(lsblk -lno MOUNTPOINTS "$DISK" | tr -d '[:space:]') ]]
}

finish_portable() {
    local dir
    for dir in "${BACKUP_DIRS[@]}"; do
        echo "Old system backup: $dir (run restore.sh there from a live USB)."
    done
    echo "The portable drive is ready. The log is on it, at /var/log/arch-install.log."
    echo "To use it, start a PC from the USB drive with its boot menu key."
    echo "The menu offers Normal (AMD, Intel, older NVIDIA), NVIDIA (GTX 16, RTX 20 and newer)"
    echo "and Safe graphics (for a black screen). SSH is off: sudo systemctl enable --now sshd"
    portable_warnings
    cp "$LOG" "$TARGET/var/log/arch-install.log" 2>/dev/null || true
    sync
    cleanup
    if ! unmount_drive; then
        die "The drive is built but still mounted. Shut this computer down before you unplug it."
    fi
    echo "Done. You can unplug the drive."
}
