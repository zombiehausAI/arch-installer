# Installs packages, configures the new system and reboots into it.
# shellcheck shell=bash

# Hostname and network profiles from the system being replaced, if readable.
load_previous() {
    [[ $MODE == keep ]] || return 0
    if mount -o ro "$SYSTEM" "$TOP" 2>/dev/null; then
        HOST_NAME=$(head -n 1 "$TOP/etc/hostname" 2>/dev/null || true)
        cp -a "$TOP/etc/NetworkManager/system-connections" "$WORK/connections" 2>/dev/null || true
        umount "$TOP"
    fi
}

install_packages() {
    local ucode=amd-ucode
    grep -q GenuineIntel /proc/cpuinfo && ucode=intel-ucode
    mkdir -p /etc/pacman.d
    curl -fsSL "https://archlinux.org/mirrorlist/?country=US&protocol=https&use_mirror_status=on" \
        | sed 's/^#Server/Server/' > /etc/pacman.d/mirrorlist
    grep -q '^Server' /etc/pacman.d/mirrorlist || die "Could not get a mirror list."
    printf '%s\n' '[options]' 'Architecture = x86_64' 'SigLevel = Required DatabaseOptional' \
        'ParallelDownloads = 5' '[core]' 'Include = /etc/pacman.d/mirrorlist' \
        '[extra]' 'Include = /etc/pacman.d/mirrorlist' > "$WORK/pacman.conf"
    pacman-key --init
    pacman-key --populate archlinux
    mkdir -p "$TARGET/etc"
    echo "KEYMAP=$KEYMAP" > "$TARGET/etc/vconsole.conf"
    local attempt
    for attempt in 1 2 3; do
        pacstrap -C "$WORK/pacman.conf" -K "$TARGET" \
            base base-devel linux linux-firmware "$ucode" btrfs-progs e2fsprogs xfsprogs f2fs-tools jfsutils dosfstools grub efibootmgr \
            networkmanager bluez sudo nano git man-db \
            plasma-meta plasma-login-manager konsole dolphin kate ark firefox noto-fonts \
            pipewire pipewire-pulse pipewire-alsa pipewire-jack wireplumber \
            mesa vulkan-radeon vulkan-intel vulkan-nouveau && return
        echo "Package install failed (attempt $attempt of 3)."
        sleep 15
    done
    die "Could not install the packages. Run the script again."
}

write_fstab() {
    local sub
    {
        echo "UUID=$(probe UUID "$SYSTEM") / btrfs defaults 0 0"
        for sub in "${SUBVOLS[@]}"; do
            echo "UUID=$(probe UUID "$SYSTEM") /$sub btrfs subvol=/@/$sub 0 0"
        done
        if [[ -n $SWAP ]]; then echo "UUID=$(probe UUID "$SWAP") swap swap defaults 0 0"; fi
        echo "UUID=$HOME_UUID /home $HOME_TYPE $(home_options) 0 0"
        echo "UUID=$(probe UUID "$ESP") /boot/efi vfat utf8,umask=0077 0 2"
    } >> "$TARGET/etc/fstab"
}

create_user() {
    if [[ $MAKE_HOME == yes ]]; then
        arch-chroot "$TARGET" useradd -m -G wheel -s /bin/bash "$USER_NAME"
    else
        arch-chroot "$TARGET" getent group "$GROUP_ID" >/dev/null \
            || arch-chroot "$TARGET" groupadd -g "$GROUP_ID" "$USER_NAME"
        arch-chroot "$TARGET" useradd -M -u "$USER_ID" -g "$GROUP_ID" -G wheel -s /bin/bash "$USER_NAME"
    fi
    printf '%s:%s\n' "$USER_NAME" "$PASS_HASH" | arch-chroot "$TARGET" chpasswd -e
    arch-chroot "$TARGET" passwd -l root
}

setup_snapper() {
    arch-chroot "$TARGET" pacman -S --noconfirm snapper snap-pac
    cp "$TARGET/usr/share/snapper/config-templates/default" "$TARGET/etc/snapper/configs/root"
    sed -i 's/^SNAPPER_CONFIGS=.*/SNAPPER_CONFIGS="root"/' "$TARGET/etc/conf.d/snapper"
    chmod 750 "$TARGET/.snapshots" "$TARGET/root"
    arch-chroot "$TARGET" systemctl enable snapper-timeline.timer snapper-cleanup.timer
}

# The command that removes the kept old system once the new one is trusted.
install_cleanup_tool() {
    install -D -m 755 "$HERE/lib/remove-old.sh" "$TARGET/usr/local/sbin/arch-remove-old"
}

configure_system() {
    local entry
    write_fstab
    install_cleanup_tool
    ln -sf "/usr/share/zoneinfo/$TIMEZONE" "$TARGET/etc/localtime"
    sed -i "s/^#$LOCALE UTF-8/$LOCALE UTF-8/" "$TARGET/etc/locale.gen"
    echo "LANG=$LOCALE" > "$TARGET/etc/locale.conf"
    echo "$HOST_NAME" > "$TARGET/etc/hostname"
    echo '%wheel ALL=(ALL:ALL) ALL' > "$TARGET/etc/sudoers.d/10-wheel"
    chmod 440 "$TARGET/etc/sudoers.d/10-wheel"
    arch-chroot "$TARGET" hwclock --systohc
    arch-chroot "$TARGET" locale-gen
    create_user
    setup_snapper
    arch-chroot "$TARGET" systemctl enable NetworkManager bluetooth plasmalogin fstrim.timer systemd-timesyncd
    if [[ -d $WORK/connections ]]; then
        cp -a "$WORK/connections/." "$TARGET/etc/NetworkManager/system-connections/"
    fi
    arch-chroot "$TARGET" mkinitcpio -P

    # The old ESP was formatted, so drop openSUSE's dead firmware entries.
    for entry in $(efibootmgr | sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\)\*\? *opensuse.*/\1/Ip'); do
        efibootmgr -b "$entry" -B >/dev/null
    done
    arch-chroot "$TARGET" grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=Arch
    arch-chroot "$TARGET" grub-mkconfig -o /boot/grub/grub.cfg
}

# Keeps the log and boots straight into Arch.
finish() {
    local entry
    entry=$(efibootmgr | sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\)\*\? Arch\([[:space:]].*\)\?$/\1/p' | head -n 1)
    if [[ -n $entry ]]; then efibootmgr --bootnext "$entry" >/dev/null; fi
    echo "Arch is installed. The log is at /var/log/arch-install.log."
    cp "$LOG" "$TARGET/var/log/arch-install.log" 2>/dev/null || true
    sync
    cleanup
    countdown "Rebooting" 30
    systemctl reboot
}

