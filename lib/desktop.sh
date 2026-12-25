# Desktop choice, its packages and display manager, and the AUR helper.
# shellcheck shell=bash disable=SC2034

DESKTOP="KDE Plasma" DESKTOP_PKGS=() DESKTOP_UNITS=() DISPLAY_MANAGER=""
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
# Sets DESKTOP_PKGS and DISPLAY_MANAGER (a service name) for the desktop named in $1 (default:
# the chosen one). The lists are minimal on purpose: the desktop, a terminal, a file manager and
# the network, sound and Bluetooth tray bits. No office suite, mail client, games or software store.
# arch-desktop uses it too, to add or remove a desktop later.
select_desktop_packages() {
    local DESKTOP=${1:-$DESKTOP}
    local gui=(noto-fonts noto-fonts-emoji xdg-user-dirs xdg-utils)
    local x11=(xorg-server network-manager-applet lightdm lightdm-gtk-greeter gvfs)
    local power=(power-profiles-daemon)
    DESKTOP_PKGS=() DESKTOP_UNITS=() DISPLAY_MANAGER=""
    case $DESKTOP in
        "KDE Plasma")
            DESKTOP_PKGS=("${gui[@]}" plasma-desktop plasma-login-manager plasma-nm plasma-pa bluedevil
                kscreen kwallet-pam xdg-desktop-portal-kde konsole dolphin
                systemsettings kinfocenter plasma-systemmonitor ksystemlog partitionmanager
                plasma-firewall plasma-disks plymouth-kcm kde-gtk-config breeze-gtk kdeplasma-addons
                drkonqi kwalletmanager print-manager skanpage okular kate ark gwenview spectacle kcalc "${power[@]}")
            DISPLAY_MANAGER=plasmalogin ;;
        GNOME)
            DESKTOP_PKGS=("${gui[@]}" gnome-shell gnome-session gdm gnome-control-center nautilus
                gnome-console gnome-keyring xdg-desktop-portal-gnome gvfs gnome-text-editor papers file-roller gpaste "${power[@]}")
            DISPLAY_MANAGER=gdm ;;
        COSMIC)
            DESKTOP_PKGS=("${gui[@]}" cosmic-session cosmic-greeter cosmic-settings cosmic-terminal cosmic-text-editor papers "${power[@]}")
            DISPLAY_MANAGER=cosmic-greeter ;;
        # The xfce4 and mate groups lack notifications, a sound control, a screen lock and (mate) a
        # terminal; Bluetooth has no tray front end outside KDE and GNOME, so blueman is added.
        Xfce)
            DESKTOP_PKGS=("${gui[@]}" "${x11[@]}" xfce4 xfce4-notifyd xfce4-pulseaudio-plugin xfce4-screensaver
                pavucontrol blueman mousepad papers xarchiver thunar-archive-plugin xfce4-clipman-plugin)
            DISPLAY_MANAGER=lightdm ;;
        Cinnamon) DESKTOP_PKGS=("${gui[@]}" "${x11[@]}" cinnamon gnome-terminal blueman xed xreader file-roller parcellite "${power[@]}"); DISPLAY_MANAGER=lightdm ;;
        MATE)
            DESKTOP_PKGS=("${gui[@]}" "${x11[@]}" mate mate-terminal mate-power-manager mate-screensaver mate-media pavucontrol blueman pluma atril engrampa parcellite)
            DISPLAY_MANAGER=lightdm ;;
        Budgie) DESKTOP_PKGS=("${gui[@]}" "${x11[@]}" budgie nautilus gnome-terminal blueman pavucontrol gnome-text-editor papers file-roller copyq "${power[@]}"); DISPLAY_MANAGER=lightdm ;;
        LXQt)
            DESKTOP_PKGS=("${gui[@]}" xorg-server network-manager-applet gvfs blueman featherpad papers lxqt sddm)
            DISPLAY_MANAGER=sddm ;;
        Hyprland)
            DESKTOP_PKGS=("${gui[@]}" "${HYPRLAND_PKGS[@]}" xorg-xwayland gnome-text-editor papers file-roller thunar-archive-plugin cliphist wofi "${power[@]}")
            DISPLAY_MANAGER=greetd ;;
        *) ;;
    esac
    if [[ " ${DESKTOP_PKGS[*]} " == *" power-profiles-daemon "* ]]; then DESKTOP_UNITS+=(power-profiles-daemon.service); fi
    # The graphical front ends for virtual machines, when there is a desktop to show them on.
    if [[ -n $DISPLAY_MANAGER ]]; then DESKTOP_PKGS+=(virt-manager virt-viewer flatpak); fi
    # What the owner's own apps (gasp, StickLock) need on a desktop; the apps themselves are not installed.
    if [[ -n $DISPLAY_MANAGER ]]; then
        DESKTOP_PKGS+=(libpulse playerctl webkit2gtk-4.1 libnotify wl-clipboard xclip libayatana-appindicator)
        # File pickers: KDE has kdialog, the others zenity. GNOME shows tray icons only with an extension.
        if [[ $DESKTOP == "KDE Plasma" ]]; then DESKTOP_PKGS+=(kdialog); else DESKTOP_PKGS+=(zenity); fi
        if [[ $DESKTOP == GNOME ]]; then DESKTOP_PKGS+=(gnome-shell-extension-appindicator); fi
    fi
    if [[ -n $DISPLAY_MANAGER && $DESKTOP != "KDE Plasma" ]]; then DESKTOP_PKGS+=(system-config-printer simple-scan); fi
}

# Wayland: KDE Plasma, GNOME, COSMIC, Budgie (Wayland-only since 10.10) and Hyprland start on
# Wayland, and apps follow (Qt, GTK, Brave and Electron pick Wayland by themselves). Xfce, Cinnamon,
# MATE and LXQt stay on X11: their Wayland sessions are experimental or missing upstream. Cinnamon's
# and Xfce's Wayland sessions are still in the login screen's session menu.

# The package whose presence means the desktop is installed (arch-desktop; may be a group).
declare -A DESKTOP_MARKER=(["KDE Plasma"]=plasma-desktop [GNOME]=gnome-shell [COSMIC]=cosmic-session
    [Xfce]=xfce4 [Cinnamon]=cinnamon [MATE]=mate [Budgie]=budgie [LXQt]=lxqt [Hyprland]=hyprland)

# KDE: the Wobbly Windows effect (part of kwin) is switched on for new users. An existing
# kwinrc (a kept home) is never touched.
setup_kde() {
    local skel=$TARGET/etc/skel/.config home=$TARGET/home/$USER_NAME/.config
    install -d "$skel"
    printf '%s\n' '[Plugins]' 'wobblywindowsEnabled=true' > "$skel/kwinrc"
    if [[ -d $TARGET/home/$USER_NAME && ! -e $home/kwinrc ]]; then
        install -d "$home"
        cp -a --no-clobber "$skel/kwinrc" "$home/kwinrc"
        arch-chroot "$TARGET" chown "$USER_NAME:" "/home/$USER_NAME/.config" "/home/$USER_NAME/.config/kwinrc"
    fi
}

# GNOME: the tray-icon and clipboard-history extensions are installed; they are also switched on by
# default for every user (a system dconf default; users can still change it).
# Budgie: CopyQ has no autostart entry of its own, so one is added.
setup_desktop_extras() {
    case $DESKTOP in
        GNOME)
            install -d "$TARGET/etc/dconf/profile" "$TARGET/etc/dconf/db/local.d"
            printf '%s\n' 'user-db:user' 'system-db:local' > "$TARGET/etc/dconf/profile/user"
            printf '%s\n' '[org/gnome/shell]' \
                "enabled-extensions=['appindicatorsupport@rgcjonas.gmail.com', 'GPaste@gnome-shell-extensions.gnome.org']" \
                > "$TARGET/etc/dconf/db/local.d/00-arch-installer"
            arch-chroot "$TARGET" dconf update || echo "Warning: dconf update failed; enable the extensions in GNOME's Extensions app." ;;
        Budgie)
            install -d "$TARGET/etc/xdg/autostart"
            printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=CopyQ' 'Exec=copyq' 'X-GNOME-Autostart-enabled=true' \
                > "$TARGET/etc/xdg/autostart/copyq.desktop" ;;
        *) ;;
    esac
}

# Turns on the display manager, or boots to a text console when there is none.
enable_desktop() {
    if ((${#DESKTOP_UNITS[@]})); then arch-chroot "$TARGET" systemctl enable "${DESKTOP_UNITS[@]}"; fi
    if [[ $DESKTOP == "KDE Plasma" ]]; then setup_kde; fi
    setup_desktop_extras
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
    aur_install_each brlaser epson-inkjet-printer-escpr2
    # Firmware for old storage controllers; it only silences mkinitcpio warnings, so it may fail.
    aur_install_each wd719x-firmware aic94xx-firmware upd72020x-fw
    rm -f "$sudoers"
}
