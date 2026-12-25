# Desktop choice, its packages and display manager, and the AUR helper.
# shellcheck shell=bash disable=SC2034

DESKTOP="KDE Plasma" DESKTOP_PKGS=() DISPLAY_MANAGER=""
DESKTOPS=("KDE Plasma" "GNOME" "COSMIC" "Xfce" "Cinnamon" "MATE" "LXQt" "Budgie" "Hyprland" "None (console login)")

ask_desktop() {
    echo
    echo "Desktop environment (only the one you pick is installed):"
    choose desktop "Desktop" "${DESKTOPS[@]}"
    DESKTOP=$CHOICE
}

# NetworkManager is the network service on every install (enabled in configure_system). Each
# desktop gets its front end: Plasma plasma-nm; GNOME built in; COSMIC cosmic-applets (pulled
# in by cosmic-session); the others nm-applet and nm-connection-editor from
# network-manager-applet. With no desktop, nmtui and nmcli do the job.
# Sets DESKTOP_PKGS and DISPLAY_MANAGER (a service name) for the chosen desktop. The lists are
# minimal on purpose: the desktop, a terminal, a file manager and the network, sound and
# Bluetooth tray bits. No office suite, mail client, games or software store.
select_desktop_packages() {
    local gui=(noto-fonts pipewire pipewire-pulse pipewire-alsa pipewire-jack wireplumber xdg-user-dirs)
    local x11=(xorg-server network-manager-applet lightdm lightdm-gtk-greeter)
    DESKTOP_PKGS=() DISPLAY_MANAGER=""
    case $DESKTOP in
        "KDE Plasma")
            DESKTOP_PKGS=("${gui[@]}" plasma-desktop plasma-login-manager plasma-nm plasma-pa bluedevil
                kscreen kwallet-pam xdg-desktop-portal-kde konsole dolphin
                systemsettings kinfocenter plasma-systemmonitor ksystemlog partitionmanager
                plasma-firewall plasma-disks plymouth-kcm kde-gtk-config breeze-gtk kdeplasma-addons
                drkonqi kwalletmanager print-manager skanpage okular kate ark gwenview spectacle kcalc)
            DISPLAY_MANAGER=plasmalogin ;;
        GNOME)
            DESKTOP_PKGS=("${gui[@]}" gnome-shell gnome-session gdm gnome-control-center nautilus
                gnome-console gnome-keyring xdg-desktop-portal-gnome gvfs)
            DISPLAY_MANAGER=gdm ;;
        COSMIC)
            DESKTOP_PKGS=("${gui[@]}" cosmic-session cosmic-greeter cosmic-settings cosmic-terminal)
            DISPLAY_MANAGER=cosmic-greeter ;;
        Xfce) DESKTOP_PKGS=("${gui[@]}" "${x11[@]}" xfce4); DISPLAY_MANAGER=lightdm ;;
        Cinnamon) DESKTOP_PKGS=("${gui[@]}" "${x11[@]}" cinnamon gnome-terminal); DISPLAY_MANAGER=lightdm ;;
        MATE) DESKTOP_PKGS=("${gui[@]}" "${x11[@]}" mate); DISPLAY_MANAGER=lightdm ;;
        Budgie) DESKTOP_PKGS=("${gui[@]}" "${x11[@]}" budgie nautilus gnome-terminal); DISPLAY_MANAGER=lightdm ;;
        LXQt)
            DESKTOP_PKGS=("${gui[@]}" xorg-server network-manager-applet lxqt sddm)
            DISPLAY_MANAGER=sddm ;;
        Hyprland)
            DESKTOP_PKGS=("${gui[@]}" "${HYPRLAND_PKGS[@]}")
            DISPLAY_MANAGER=greetd ;;
        *) ;;
    esac
    # The graphical front ends for virtual machines, when there is a desktop to show them on.
    if [[ -n $DISPLAY_MANAGER ]]; then DESKTOP_PKGS+=(virt-manager virt-viewer); fi
    if [[ -n $DISPLAY_MANAGER && $DESKTOP != "KDE Plasma" ]]; then DESKTOP_PKGS+=(system-config-printer simple-scan); fi
}

# Turns on the display manager, or boots to a text console when there is none.
enable_desktop() {
    if [[ -n $DISPLAY_MANAGER ]]; then
        arch-chroot "$TARGET" systemctl enable "$DISPLAY_MANAGER"
        if [[ $DESKTOP == Hyprland ]]; then setup_hyprland; fi
    else
        arch-chroot "$TARGET" systemctl set-default multi-user.target
    fi
}

# Builds paru from the AUR as the new user. A failure is only a warning.
setup_aur() {
    local sudoers=$TARGET/etc/sudoers.d/99-aur-build
    echo "$USER_NAME ALL=(ALL:ALL) NOPASSWD: ALL" > "$sudoers"
    chmod 440 "$sudoers"
    if ! arch-chroot "$TARGET" runuser -l "$USER_NAME" -c \
        'dir=$(mktemp -d) && git clone --depth 1 https://aur.archlinux.org/paru-bin.git "$dir" && cd "$dir" && makepkg -si --noconfirm'; then
        echo "Warning: the AUR helper was not installed. Later: git clone https://aur.archlinux.org/paru-bin.git"
    fi
    install_aur_apps
    # Printer drivers: brlaser for Brother lasers (HL-2270DW and more), ESC/P-R for Epson (M2170, ET, L series).
    if ! arch-chroot "$TARGET" runuser -l "$USER_NAME" -c \
        'paru -S --noconfirm --needed brlaser epson-inkjet-printer-escpr2'; then
        echo "Warning: the printer drivers were not installed. Later: paru -S brlaser epson-inkjet-printer-escpr2"
    fi
    # Firmware for old storage controllers; it only silences mkinitcpio warnings, so it may fail.
    if ! arch-chroot "$TARGET" runuser -l "$USER_NAME" -c \
        'paru -S --noconfirm --needed wd719x-firmware aic94xx-firmware upd72020x-fw'; then
        echo "Warning: the extra AUR firmware was not installed (only old SCSI/USB controllers need it)."
    fi
    rm -f "$sudoers"
}
