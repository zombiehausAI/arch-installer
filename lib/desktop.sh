# Desktop choice, its packages and display manager, and the AUR helper.
# shellcheck shell=bash disable=SC2034

DESKTOP="KDE Plasma" DESKTOP_PKGS=() DISPLAY_MANAGER="" APPS=""
DESKTOPS=("KDE Plasma" "GNOME" "COSMIC" "Xfce" "Cinnamon" "MATE" "LXQt" "Budgie" "None (console login)")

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
                kscreen kwallet-pam xdg-desktop-portal-kde konsole dolphin)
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
        *) ;;
    esac
    case ",$APPS," in *,firefox,*) DESKTOP_PKGS+=(firefox) ;; esac
}

# Applications to add: brave and vscodium come from the AUR, firefox from the repos.
ask_apps() {
    local app
    APPS=""
    if [[ $DESKTOP == None* ]]; then return 0; fi
    while true; do
        ask_text apps "Applications to install: brave, vscodium, firefox (comma list, or none)" "brave,vscodium"
        APPS=${TEXT// /}
        if [[ ${APPS,,} == none || -z $APPS ]]; then APPS=""; break; fi
        for app in ${APPS//,/ }; do
            case $app in brave | vscodium | firefox) ;; *) APPS="?"; break ;; esac
        done
        if [[ $APPS != "?" ]]; then break; fi
        if answered apps || [[ $UNATTENDED == yes ]]; then die "Unknown application in: $TEXT"; fi
        echo "Choose from: brave, vscodium, firefox, none."
    done
}

# Turns on the display manager, or boots to a text console when there is none.
enable_desktop() {
    if [[ -n $DISPLAY_MANAGER ]]; then
        arch-chroot "$TARGET" systemctl enable "$DISPLAY_MANAGER"
    else
        arch-chroot "$TARGET" systemctl set-default multi-user.target
    fi
}

# Browsers and editors from the AUR, as the new user (paru is already built). Failure only warns.
install_aur_apps() {
    local aur=() app
    for app in ${APPS//,/ }; do
        case $app in brave) aur+=(brave-bin) ;; vscodium) aur+=(vscodium-bin) ;; esac
    done
    ((${#aur[@]})) || return 0
    if ! arch-chroot "$TARGET" runuser -l "$USER_NAME" -c "paru -S --noconfirm --needed ${aur[*]}"; then
        echo "Warning: ${aur[*]} was not installed. Later: paru -S ${aur[*]}"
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
    # Firmware for old storage controllers; it only silences mkinitcpio warnings, so it may fail.
    if ! arch-chroot "$TARGET" runuser -l "$USER_NAME" -c \
        'paru -S --noconfirm --needed wd719x-firmware aic94xx-firmware upd72020x-fw'; then
        echo "Warning: the extra AUR firmware was not installed (only old SCSI/USB controllers need it)."
    fi
    rm -f "$sudoers"
}
