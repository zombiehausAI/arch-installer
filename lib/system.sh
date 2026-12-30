# Installs packages, configures the new system and reboots into it.
# shellcheck shell=bash

# All firmware Arch packages, and both CPU microcode packages (the initramfs uses the right one).
FIRMWARE_PKGS=(linux-firmware linux-firmware-liquidio linux-firmware-marvell linux-firmware-mellanox
    linux-firmware-nfp linux-firmware-qcom linux-firmware-qlogic sof-firmware alsa-firmware
    alsa-ucm-conf wireless-regdb iw fwupd amd-ucode intel-ucode)

# Hostname and network profiles from the system being replaced, if readable.
load_previous() {
    [[ $MODE == keep ]] || return 0
    if mount -o ro "$SYSTEM" "$TOP" 2>/dev/null; then
        HOST_NAME=$(head -n 1 "$TOP/etc/hostname" 2>/dev/null || true)
        OLD_TZ=$(readlink "$TOP/etc/localtime" 2>/dev/null | sed 's#.*/zoneinfo/##' || true)
        cp -a "$TOP/etc/NetworkManager/system-connections" "$WORK/connections" 2>/dev/null || true
        umount "$TOP"
    fi
}

# Offers to bring this live session's saved Wi-Fi and network settings to the new system.
ask_network() {
    local file name
    COPY_NET=no
    compgen -G "$LIVE_NET/*.nmconnection" >/dev/null || return 0
    echo
    echo "Network connections saved in this live session:"
    for file in "$LIVE_NET"/*.nmconnection; do
        name=$(sed -n 's/^id=//p' "$file" | head -n 1)
        echo "  ${name:-${file##*/}}"
    done
    if ask_yes_no copy_network "Copy them to the new system? (Wi-Fi passwords are saved there too)" "${NET_DEFAULT:-yes}"; then
        COPY_NET=yes
    fi
}

# Wi-Fi at the console and elsewhere: this live session's regulatory country (so every channel
# and power level is allowed), and a note on how to connect when there is no desktop.
setup_wifi() {
    local country
    country=$(iw reg get 2>/dev/null | sed -n 's/^country \([A-Z][A-Z]\):.*/\1/p' | head -n 1 || true)
    if [[ -n $country ]]; then
        echo "options cfg80211 ieee80211_regdom=$country" > "$TARGET/etc/modprobe.d/cfg80211.conf"
    fi
    if [[ -z $DISPLAY_MANAGER ]]; then
        printf '%s\n' 'Network: run nmtui for a menu, or' \
            '  nmcli device wifi connect "SSID" password "PASSWORD"' \
            '  nmcli device status' > "$TARGET/etc/motd"
    fi
}

copy_live_network() {
    local file target dir=$TARGET/etc/NetworkManager/system-connections
    [[ $COPY_NET == yes ]] || return 0
    install -d -m 700 "$dir"
    for file in "$LIVE_NET"/*.nmconnection; do
        target=$dir/${file##*/}
        install -m 600 "$file" "$target"
        # Made for the live user only; the new system needs them for everyone.
        sed -i '/^permissions=/d' "$target"
        if grep -qE '^(psk|password)-flags=[12]$' "$target"; then
            echo "Note: ${file##*/} keeps its password in the live user's keyring, so it was not copied."
        fi
    done
}

# Writes a mirror list to file $1. A portable drive is made without writing to this computer:
# the list is the Arch host's own, or a fresh one.
get_mirrorlist() {
    local out=$1 cc
    if portable && [[ -z ${ARCH_INSTALLER_ROOT:-} && $(live_family) == arch ]] \
        && grep -qs '^Server' /etc/pacman.d/mirrorlist; then
        cp /etc/pacman.d/mirrorlist "$out"
        return
    fi
    cc=$(timezone_country)
    if ! curl -fsSL --retry 3 -m 30 "https://archlinux.org/mirrorlist/?country=${cc:-US}&protocol=https&use_mirror_status=on" \
        | sed 's/^#Server/Server/' > "$out" || ! grep -q '^Server' "$out"; then
        echo "Warning: no mirror list from archlinux.org; using Arch's worldwide mirror."
        # shellcheck disable=SC2016 # pacman fills these in
        echo 'Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch' > "$out"
    fi
}

install_packages() {
    local pkgs mirrors=/etc/pacman.d/mirrorlist strap=(-K)
    # -M: pacstrap must not copy this computer's list over the one chosen for the drive.
    if portable; then mirrors=$WORK/mirrorlist strap+=(-M); else mkdir -p /etc/pacman.d; fi
    get_mirrorlist "$mirrors"
    grep -q '^Server' "$mirrors" || die "Could not get a mirror list."
    printf '%s\n' '[options]' 'Architecture = x86_64' 'SigLevel = Required DatabaseOptional' \
        'ParallelDownloads = 5' '[core]' "Include = $mirrors" \
        '[extra]' "Include = $mirrors" > "$WORK/pacman.conf"
    # A portable drive is made without touching a keyring this computer already has.
    if ! portable || [[ ! -s /etc/pacman.d/gnupg/pubring.gpg ]]; then
        pacman-key --init
        pacman-key --populate archlinux
    fi
    select_desktop_packages
    pkgs=(base base-devel linux "${FIRMWARE_PKGS[@]}" "${BASE_EXTRAS[@]}" btrfs-progs e2fsprogs xfsprogs f2fs-tools jfsutils
        dosfstools mtools exfatprogs ntfs-3g ntfsprogs udftools grub efibootmgr networkmanager bluez sudo nano git man-db plymouth sbsigntools mokutil
        snapper snap-pac grub-btrfs inotify-tools mesa vulkan-radeon vulkan-intel intel-media-driver
        "${DESKTOP_PKGS[@]}")
    if portable; then pkgs+=(zram-generator); fi
    mkdir -p "$TARGET/etc"
    echo "KEYMAP=$KEYMAP" > "$TARGET/etc/vconsole.conf"
    local attempt
    for attempt in 1 2 3; do
        if pacstrap -C "$WORK/pacman.conf" "${strap[@]}" "$TARGET" "${pkgs[@]}"; then
            if portable; then install -D -m 644 "$mirrors" "$TARGET/etc/pacman.d/mirrorlist"; fi
            return
        fi
        echo "Package install failed (attempt $attempt of 3)."
        sleep 15
    done
    die "Could not install the packages. Run the script again."
}

write_fstab() {
    local sub
    {
        echo "UUID=$(probe UUID "$SYSTEM") / btrfs $BTRFS_MOUNT 0 0"
        for sub in "${SUBVOLS[@]}"; do
            echo "UUID=$(probe UUID "$SYSTEM") /$sub btrfs $(portable && echo "$BTRFS_MOUNT,")subvol=/@/$sub 0 0"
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
    cp "$TARGET/usr/share/snapper/config-templates/default" "$TARGET/etc/snapper/configs/root"
    sed -i 's/^SNAPPER_CONFIGS=.*/SNAPPER_CONFIGS="root"/' "$TARGET/etc/conf.d/snapper"
    chmod 750 "$TARGET/.snapshots" "$TARGET/root"
    arch-chroot "$TARGET" systemctl enable snapper-timeline.timer snapper-cleanup.timer
    setup_home_snapper
}

# The command that removes the kept old system once the new one is trusted.
install_cleanup_tool() {
    install -D -m 755 "$HERE/lib/remove-old.sh" "$TARGET/usr/local/sbin/arch-remove-old"
}

configure_system() {
    write_fstab
    setup_tuning
    install_cleanup_tool
    ln -sf "/usr/share/zoneinfo/$TIMEZONE" "$TARGET/etc/localtime"
    sed -i "s/^#$LOCALE UTF-8/$LOCALE UTF-8/" "$TARGET/etc/locale.gen"
    echo "LANG=$LOCALE" > "$TARGET/etc/locale.conf"
    echo "$HOST_NAME" > "$TARGET/etc/hostname"
    echo '%wheel ALL=(ALL:ALL) ALL' > "$TARGET/etc/sudoers.d/10-wheel"
    chmod 440 "$TARGET/etc/sudoers.d/10-wheel"
    # Local time, so that a Windows PC keeps its clock. For a portable drive only the drive is
    # told: hwclock would set the building computer's clock.
    if portable; then
        printf '%s\n' '0.0 0 0.0' '0' 'LOCAL' > "$TARGET/etc/adjtime"
    else
        arch-chroot "$TARGET" hwclock --systohc --localtime
    fi
    arch-chroot "$TARGET" locale-gen
    create_user
    setup_snapper
    arch-chroot "$TARGET" systemctl enable NetworkManager bluetooth fstrim.timer systemd-timesyncd
    enable_desktop
    if [[ -d $WORK/connections ]]; then
        cp -a "$WORK/connections/." "$TARGET/etc/NetworkManager/system-connections/"
    fi
    copy_live_network
    setup_wifi
    setup_plymouth
    if portable; then setup_portable_files; fi
    arch-chroot "$TARGET" mkinitcpio -P
    if portable; then setup_portable_boot; else setup_boot; fi
    setup_gaming_system
    setup_virtualization
    install_repo_apps
    remember_declined_apps
    setup_aur
    setup_razer
    setup_default_browser
    install_extras
    setup_ui
    save_defaults
    setup_flathub
    note_flatpak_conflicts
}

# Keeps the log and boots straight into Arch.
finish() {
    local entry dir
    if portable; then
        finish_portable
        return
    fi
    entry=$(efibootmgr | sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\)\*\? Arch\([[:space:]].*\)\?$/\1/p' | head -n 1)
    if [[ -n $entry ]]; then efibootmgr --bootnext "$entry" >/dev/null; fi
    for dir in "${BACKUP_DIRS[@]}"; do
        echo "Old system backup: $dir (run restore.sh there from a live USB)."
    done
    case $SB_PLAN in
        shim)
            echo "Secure Boot: on the first boot a blue screen appears. Choose Enroll MOK, Continue, Yes,"
            echo "type your account password, then Reboot. Then turn Secure Boot on if it is off." ;;
        failed) echo "Secure Boot: setup failed. Keep Secure Boot off in the firmware." ;;
        *) echo "Secure Boot: not set up. Keep it off in the firmware." ;;
    esac
    echo "Arch is installed. The log is at /var/log/arch-install.log."
    cp "$LOG" "$TARGET/var/log/arch-install.log" 2>/dev/null || true
    sync
    cleanup
    if window; then
        ask_yes_no reboot "Arch is installed. Restart now?" yes \
            || { echo "Done. Reboot when you are ready."; return 0; }
    elif answered reboot && [[ ${ANSWERS[reboot]} == no ]]; then
        echo "Done. Reboot when you are ready."
        return 0
    else
        countdown "Rebooting" 30
    fi
    # From inside the bootstrap image, the script around it does the reboot.
    if [[ -n ${ARCH_INSTALLER_ROOT:-} ]]; then
        : > /tmp/arch-installer.reboot
        return 0
    fi
    systemctl reboot
}

