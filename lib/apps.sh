# Optional applications and system extras: what you can pick, and how each is installed.
# shellcheck shell=bash disable=SC2034

APPS=""
# What the install offers as its answer to "Applications" (arch-apps uses the same lists).
DEFAULT_APPS="brave,vscodium,vlc,obs,discord,mumble,moonlight,sunshine,steam,wine,dxvk,game-libs,lug-helper,python312"
DEFAULT_APPS_CONSOLE="python312"
# Repo packages for each choice (a name can also be in APP_AUR). 32-bit ones need multilib.
declare -A APP_REPO=(
    [steam]="lib32-mesa lib32-vulkan-radeon lib32-vulkan-intel steam steam-devices ttf-liberation ntsync-autoload"
    [wine]="wine winetricks wine-mono wine-gecko ntsync-autoload"
    [lug-helper]="zenity polkit"
    [dxvk]="vulkan-icd-loader lib32-vulkan-icd-loader vkd3d lib32-vkd3d lib32-gnutls lib32-libpulse lib32-pipewire lib32-alsa-plugins"
    [game-libs]="openal libva lib32-libva sdl2-compat sdl3 lib32-sdl3"
    [discord]="discord"
    [mumble]="mumble"
    [obs]="obs-studio v4l2loopback-dkms"
    [moonlight]="moonlight-qt"
    [python312]="uv"
    [vlc]="vlc"
    [lutris]="lutris"
    [gamescope]="gamescope"
    [gamemode]="gamemode lib32-gamemode"
    [mangohud]="mangohud"
    [protontricks]="protontricks"
    [lact]="lact"
    [vulkan-tools]="vulkan-tools mesa-utils"
    [btrbk]="btrbk"
    [linux-lts]="linux-lts linux-lts-headers"
    [linux-zen]="linux-zen linux-zen-headers"
    [zram-generator]="zram-generator"
    [nftables]="nftables"
    [zsh]="zsh"
    [tmux]="tmux"
    [neovim]="neovim"
    [btop]="btop"
    [ripgrep]="ripgrep fd"
    [fastfetch]="fastfetch"
)
declare -A APP_AUR=(
    [brave]="brave-bin brave-origin-bin"
    [vscodium]="vscodium-bin"
    [lug-helper]="lug-helper"
    [protonup-qt]="protonup-qt"
    [dxvk]="dxvk-bin"
    [sunshine]="sunshine"
    [python312]="python312"
)
declare -A APP_SERVICE=([nftables]="nftables.service" [lact]="lactd.service")
GAMING_APPS=(steam wine dxvk game-libs sunshine lug-helper lutris gamescope gamemode mangohud protontricks protonup-qt lact)

# Packages every install gets, besides the desktop and firmware.
BASE_EXTRAS=(reflector pacman-contrib bluez-utils pciutils usbutils man-pages smartmontools
    nvme-cli lm_sensors rsync wget unzip zip bash-completion openssh ufw ffmpeg
    qemu-desktop libvirt edk2-ovmf swtpm dnsmasq dmidecode virtiofsd cabextract 7zip
    cups cups-filters ghostscript gutenprint avahi nss-mdns ipp-usb sane sane-airscan dkms linux-headers
    pipewire pipewire-pulse pipewire-alsa pipewire-jack wireplumber rtkit alsa-utils)

show_app_choices() {
    echo
    echo "Applications and extras (comma list, or none). Choose from:"
    echo "  browser, editor, media: brave (with brave-origin) vscodium vlc obs"
    echo "  chat and streaming: discord mumble moonlight sunshine (game streaming host)"
    echo "  games: steam wine dxvk game-libs lug-helper lutris gamescope gamemode mangohud protontricks"
    echo "         protonup-qt lact vulkan-tools"
    echo "  system: btrbk linux-lts linux-zen zram-generator nftables"
    echo "  shell and tools: zsh tmux neovim btop ripgrep fastfetch"
    echo "  python: python312 (Python 3.12 next to the system Python, with uv)"
}

ask_apps() {
    local app default=$DEFAULT_APPS bad
    if [[ $DESKTOP == None* ]]; then default=$DEFAULT_APPS_CONSOLE; fi
    APPS=""
    show_app_choices
    while true; do
        ask_text apps "Applications" "$default"
        APPS=${TEXT// /}
        if [[ ${APPS,,} == none || -z $APPS ]]; then APPS=""; break; fi
        bad=""
        for app in ${APPS//,/ }; do
            if [[ -z ${APP_REPO[$app]:-} && -z ${APP_AUR[$app]:-} ]]; then bad=$app; break; fi
        done
        if [[ -z $bad ]]; then break; fi
        if answered apps || [[ $UNATTENDED == yes ]]; then die "Unknown application: $bad"; fi
        echo "Unknown application: $bad"
    done
}

has_app() { [[ ",$APPS," == *",$1,"* ]]; }

is_gaming() {
    local app
    for app in "${GAMING_APPS[@]}"; do
        if has_app "$app"; then return 0; fi
    done
    return 1
}

# What games need from the system, as on a working gaming install: more memory maps than the
# kernel default (Star Citizen asks for 16777216, the default is 1048576), /dev/uinput for
# Steam Input and remappers, and the user in the groups that own GPU and input devices.
# Controller udev rules come with steam-devices, and ntsync with ntsync-autoload.
setup_gaming_system() {
    is_gaming || return 0
    echo 'vm.max_map_count = 16777216' > "$TARGET/etc/sysctl.d/80-gaming.conf"
    echo uinput > "$TARGET/etc/modules-load.d/uinput.conf"
    arch-chroot "$TARGET" usermod -aG video,render,input "$USER_NAME"
    setup_sunshine
}

# Sunshine (game streaming host): the firewall opens its default ports (streaming and the 47990 web UI) once, at first boot
# (ufw cannot add rules in a chroot), and its user service is enabled after the AUR build (install_aur_apps).
setup_sunshine() {
    has_app sunshine || return 0
    local rule="" r
    for r in 47984/tcp 47989/tcp 47990/tcp 48010/tcp 47998:48000/udp 48002/udp 48010/udp; do
        rule+="ExecStart=/usr/bin/ufw allow $r"$'\n'
    done
    printf '%s\n' '[Unit]' 'Description=Open the Sunshine streaming ports (first boot)' 'After=ufw.service arch-firewall-ssh.service' \
        'Requires=ufw.service' '' '[Service]' 'Type=oneshot' "${rule%$'\n'}" \
        'ExecStartPost=/usr/bin/systemctl disable arch-firewall-sunshine.service' '' '[Install]' \
        'WantedBy=multi-user.target' > "$TARGET/etc/systemd/system/arch-firewall-sunshine.service"
    enable_units arch-firewall-sunshine.service
}

# Repo applications, in the new system. Steam and gamemode are 32-bit, so multilib is turned
# on; the 32-bit GPU drivers come first so pacman never asks which Vulkan driver to use.
install_repo_apps() {
    local app words pkgs=() services=()
    for app in ${APPS//,/ }; do
        if [[ -n ${APP_REPO[$app]:-} ]]; then
            read -ra words <<< "${APP_REPO[$app]}"
            pkgs+=("${words[@]}")
        fi
        if [[ -n ${APP_SERVICE[$app]:-} ]]; then services+=("${APP_SERVICE[$app]}"); fi
    done
    ((${#pkgs[@]})) || return 0
    mapfile -t pkgs < <(printf '%s\n' "${pkgs[@]}" | awk '!seen[$0]++')
    sed -i '/^#\[multilib\]/{s/^#//;n;s/^#//}' "$TARGET/etc/pacman.conf"
    if ! arch-chroot "$TARGET" pacman -Sy --noconfirm --needed "${pkgs[@]}"; then
        echo "Warning: ${pkgs[*]} was not all installed. Run pacman -S on them later."
        return 0
    fi
    if has_app obs; then
        # The virtual camera: the module loads at boot, as one device that apps see as a camera.
        echo v4l2loopback > "$TARGET/etc/modules-load.d/v4l2loopback.conf"
        echo 'options v4l2loopback exclusive_caps=1 card_label="OBS Virtual Camera"' \
            > "$TARGET/etc/modprobe.d/v4l2loopback.conf"
    fi
    if has_app linux-lts || has_app linux-zen; then
        arch-chroot "$TARGET" grub-mkconfig -o /boot/grub/grub.cfg
    fi
    if has_app zram-generator; then
        printf '%s\n' '[zram0]' 'zram-size = min(ram / 2, 16384)' 'compression-algorithm = zstd' \
            'swap-priority = 100' > "$TARGET/etc/systemd/zram-generator.conf"
    fi
    ((${#services[@]})) && enable_units "${services[@]}"
    return 0
}

# AUR applications, as the new user (paru is already built). Failure only warns.
install_aur_apps() {
    local aur=() app
    for app in ${APPS//,/ }; do
        if [[ -n ${APP_AUR[$app]:-} ]]; then aur+=("${APP_AUR[$app]}"); fi
    done
    ((${#aur[@]})) || return 0
    if ! arch-chroot "$TARGET" runuser -l "$USER_NAME" -c "paru -S --noconfirm --needed ${aur[*]}"; then
        echo "Warning: ${aur[*]} was not installed. Later: paru -S ${aur[*]}"
    fi
    if has_app sunshine; then
        arch-chroot "$TARGET" systemctl --global enable sunshine.service \
            || echo "Warning: the Sunshine user service was not enabled."
    fi
}

# Your own additions from the answers file: extra_packages, extra_aur, extra_services, and
# post_install (a script run inside the new system as root, at the very end).
install_extras() {
    local -a xpkgs xservices
    local xaur=${ANSWERS[extra_aur]:-} script=${ANSWERS[post_install]:-}
    IFS=', ' read -r -a xpkgs <<< "${ANSWERS[extra_packages]:-}"
    IFS=', ' read -r -a xservices <<< "${ANSWERS[extra_services]:-}"
    if ((${#xpkgs[@]})); then
        arch-chroot "$TARGET" pacman -S --noconfirm --needed "${xpkgs[@]}" \
            || echo "Warning: extra_packages were not all installed."
    fi
    if [[ -n $xaur ]]; then
        arch-chroot "$TARGET" runuser -l "$USER_NAME" -c "paru -S --noconfirm --needed ${xaur//,/ }" \
            || echo "Warning: extra_aur were not all installed."
    fi
    if ((${#xservices[@]})); then enable_units "${xservices[@]}"; fi
    if [[ -n $script ]]; then
        install -m 755 "$script" "$TARGET/root/post-install.sh"
        arch-chroot "$TARGET" /root/post-install.sh || echo "Warning: post_install exited with an error."
        rm -f "$TARGET/root/post-install.sh"
    fi
    return 0
}

# Flatpak apps in a kept home whose native version this install added: the Flatpak id, and
# the application choice (see APP_REPO) that brings the native one.
declare -A FLATPAK_NATIVE=(
    [com.obsproject.Studio]="obs obs-studio"
    [com.moonlight_stream.Moonlight]="moonlight moonlight-qt"
    [dev.lizardbyte.app.Sunshine]="sunshine sunshine"
    [com.discordapp.Discord]="discord discord"
    [info.mumble.Mumble]="mumble mumble"
    [org.videolan.VLC]="vlc vlc"
    [com.valvesoftware.Steam]="steam steam"
    [net.lutris.Lutris]="lutris lutris"
    [com.brave.Browser]="brave brave-bin"
    [com.vscodium.codium]="vscodium vscodium-bin"
    [net.davidotek.pupgui2]="protonup-qt protonup-qt"
)

# A kept home can hold user Flatpaks. This system has no Flatpak, so they cannot run, and the
# native versions installed here read other folders. Nothing is deleted: a note in the home
# lists the apps that exist twice and what to do. An existing note is never overwritten.
note_flatpak_conflicts() {
    local home=$TARGET/home/$USER_NAME note=$TARGET/home/$USER_NAME/FLATPAK-CONFLICTS.txt
    local id choice pkg lines=()
    [[ -d $home/.local/share/flatpak/app && ! -e $note ]] || return 0
    for id in "${!FLATPAK_NATIVE[@]}"; do
        read -r choice pkg <<< "${FLATPAK_NATIVE[$id]}"
        if [[ -d $home/.local/share/flatpak/app/$id ]] && has_app "$choice"; then
            lines+=("  $id   (native: $pkg)")
        fi
    done
    ((${#lines[@]})) || return 0
    {
        echo "Apps installed twice: Flatpak (from your old system) and native (from this install)"
        echo "======================================================================================"
        echo
        printf '%s\n' "${lines[@]}" | sort
        echo
        echo "Flatpak is not installed on this system, so the Flatpak copies cannot start. The native"
        echo "versions keep their settings in ~/.config, not in ~/.var/app, so old settings were not"
        echo "carried over. Nothing was deleted. Pick one for each app:"
        echo
        echo "KEEP THE NATIVE VERSION and remove the Flatpak copy:"
        echo "  rm -rf ~/.local/share/flatpak/app/<id>"
        echo "  Your old settings stay in ~/.var/app/<id>. Copy what you want to the native app's"
        echo "  folder in ~/.config first, then delete ~/.var/app/<id> when you no longer need it."
        echo "  If no Flatpak apps are left, ~/.local/share/flatpak (the runtimes) can go too."
        echo
        echo "KEEP THE FLATPAK VERSION and remove the native one:"
        echo "  sudo pacman -S flatpak"
        echo "  sudo pacman -Rns <native package>"
        echo "  Flatpak must stay user-scope: use 'flatpak --user ...' only."
        echo
        echo "Delete this file when you are done; it is only written once."
    } > "$note"
    arch-chroot "$TARGET" chown "$USER_NAME:" "/home/$USER_NAME/FLATPAK-CONFLICTS.txt" || true
    echo "Note written to ~/FLATPAK-CONFLICTS.txt: some apps exist as Flatpak and native."
}
