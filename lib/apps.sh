# Optional applications and system extras: what you can pick, and how each is installed.
# shellcheck shell=bash disable=SC2034

APPS=""
INSTALL_UI=no
UI_DECLINED=no
# What the install offers as its answer to "Applications" (arch-apps uses the same lists).
DEFAULT_APPS="brave,vscodium,vlc,obs,discord,mumble,moonlight,sunshine,steam,wine,dxvk,game-libs,lug-helper,openrazer,polychromatic,vulkan-tools,btrbk,base-devel,git,python312"
DEFAULT_APPS_CONSOLE="base-devel,git,btrbk,python312"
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
    [nzbget]="nzbget unrar 7zip"
    [nvidia]="nvidia-open-dkms nvidia-utils lib32-nvidia-utils libva-nvidia-driver"
    [openrazer]="openrazer-daemon openrazer-driver-dkms python-openrazer"
    [vulkan-tools]="vulkan-tools mesa-utils"
    [btrbk]="btrbk"
    [base-devel]="base-devel"
    [git]="git"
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
    [polychromatic]="polychromatic"
    [input-remapper]="input-remapper"
    [proton-mail]="proton-mail-bin"
    [python312]="python312"
)
# The headings of Arch Control's Apps screen.
declare -A APP_CATEGORY=(
    [brave]="Internet" [nzbget]="Internet"
    [discord]="Chat and mail" [mumble]="Chat and mail" [proton-mail]="Chat and mail"
    [vlc]="Sound and video" [obs]="Sound and video"
    [steam]="Games" [wine]="Games" [dxvk]="Games" [game-libs]="Games" [lug-helper]="Games" [lutris]="Games"
    [gamescope]="Games" [gamemode]="Games" [mangohud]="Games" [protontricks]="Games" [protonup-qt]="Games"
    [moonlight]="Game streaming" [sunshine]="Game streaming"
    [vscodium]="Development" [git]="Development" [base-devel]="Development" [python312]="Development"
    [neovim]="Development"
    [openrazer]="Hardware" [polychromatic]="Hardware" [input-remapper]="Hardware" [lact]="Hardware"
    [nvidia]="Hardware"
    [btrbk]="System" [linux-lts]="System" [linux-zen]="System" [zram-generator]="System" [nftables]="System"
    [vulkan-tools]="System"
    [zsh]="Terminal" [tmux]="Terminal" [btop]="Terminal" [ripgrep]="Terminal" [fastfetch]="Terminal"
)
declare -A APP_SERVICE=([nftables]="nftables.service" [lact]="lactd.service")
GAMING_APPS=(steam wine dxvk game-libs sunshine lug-helper lutris gamescope gamemode mangohud protontricks protonup-qt lact)

# Packages every install gets, besides the desktop and firmware.
BASE_EXTRAS=(reflector pacman-contrib libnotify bluez-utils pciutils usbutils man-pages smartmontools
    nvme-cli lm_sensors rsync wget unzip zip bash-completion openssh ufw ffmpeg
    qemu-desktop libvirt edk2-ovmf swtpm dnsmasq dmidecode virtiofsd cabextract 7zip
    cdrtools virt-firmware python shellcheck
    cups cups-filters ghostscript gutenprint avahi nss-mdns ipp-usb sane sane-airscan dkms linux-headers
    pipewire pipewire-pulse pipewire-alsa pipewire-jack wireplumber rtkit alsa-utils)

# default_apps and default_apps_console (--config or a defaults.conf) replace the lists above.
apply_default_apps() {
    local app list
    DEFAULT_APPS=${ANSWERS[default_apps]-$DEFAULT_APPS}
    DEFAULT_APPS_CONSOLE=${ANSWERS[default_apps_console]-$DEFAULT_APPS_CONSOLE}
    DEFAULT_APPS=${DEFAULT_APPS// /} DEFAULT_APPS_CONSOLE=${DEFAULT_APPS_CONSOLE// /}
    if [[ ${DEFAULT_APPS,,} == none ]]; then DEFAULT_APPS=""; fi
    if [[ ${DEFAULT_APPS_CONSOLE,,} == none ]]; then DEFAULT_APPS_CONSOLE=""; fi
    list="$DEFAULT_APPS,$DEFAULT_APPS_CONSOLE"
    for app in ${list//,/ }; do
        [[ -n ${APP_REPO[$app]:-}${APP_AUR[$app]:-} ]] \
            || die "Unknown application in the defaults: $app (other packages go in extra_packages or extra_aur)"
    done
}

# Keeps the defaults that came from --config for arch-apps and arch-tools on the new system.
# Those from the release's defaults.conf are installed with the tools and are not repeated here,
# so that a newer release can change them.
save_defaults() {
    local key out=$TARGET/etc/arch-installer/defaults.conf lines=()
    local -A release=()
    if [[ -f $HERE/defaults.conf ]]; then parse_conf "$HERE/defaults.conf" release; fi
    for key in "${DEFAULTS_KEYS[@]}"; do
        if answered "$key" && [[ -z ${release[$key]+x} || ${release[$key]} != "${ANSWERS[$key]}" ]]; then
            lines+=("$key=${ANSWERS[$key]}")
        fi
    done
    ((${#lines[@]})) || return 0
    install -d "$TARGET/etc/arch-installer"
    printf '%s\n' '# Your defaults from the install, used by arch-apps and arch-tools. Edit freely.' \
        "${lines[@]}" > "$out"
}

# Steam and other 32-bit packages come from multilib, which is off in a new pacman.conf.
enable_multilib() { sed -i '/^#\[multilib\]/{s/^#//;n;s/^#//}' "$TARGET/etc/pacman.conf"; }

show_app_choices() {
    echo
    echo "Applications and extras (comma list, or none). Choose from:"
    echo "  browser, editor, media: brave (with brave-origin) vscodium vlc obs"
    echo "  chat and streaming: discord mumble moonlight sunshine (game streaming host)"
    echo "  games: steam wine dxvk game-libs lug-helper lutris gamescope gamemode mangohud protontricks"
    echo "         protonup-qt lact"
    echo "  Razer devices: openrazer (driver and daemon), polychromatic (settings app)"
    echo "  mail and downloads: proton-mail nzbget (Usenet downloader)"
    echo "  graphics: nvidia (experimental; only for GTX 16, RTX 20 and newer cards)"
    echo "  input devices: input-remapper (change what keys and buttons do)"
    echo "  tools (all default): vulkan-tools btrbk base-devel git"
    echo "  system: linux-lts linux-zen zram-generator nftables"
    echo "  shell and tools: zsh tmux neovim btop ripgrep fastfetch"
    echo "  python: python312 (Python 3.12 next to the system Python, with uv)"
}

ask_apps() {
    local app default=$DEFAULT_APPS bad
    if [[ $DESKTOP == None* ]]; then default=$DEFAULT_APPS_CONSOLE; fi
    APPS=""
    show_app_choices
    while true; do
        if window && ! answered apps; then
            ask_apps_window "$default"
        else
            ask_text apps "Applications" "$default"
        fi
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

# The window shows the applications as boxes to tick: name|category for each.
ask_apps_window() {
    local app items=()
    while read -r app; do items+=("$app|${APP_CATEGORY[$app]:-Other}"); done \
        < <(printf '%s\n' "${!APP_REPO[@]}" "${!APP_AUR[@]}" | sort -u)
    ask_window multi apps "Applications" "$1" "${items[@]}"
    TEXT=$REPLY
}

# A default app left out here counts as removed, so a later arch-apps does not install it.
remember_declined_apps() {
    local app default=$DEFAULT_APPS REMOVED_FILE=$TARGET/etc/arch-installer/removed-apps
    if [[ $DESKTOP == None* ]]; then default=$DEFAULT_APPS_CONSOLE; fi
    for app in ${default//,/ }; do
        if has_app "$app"; then forget_removed "$app"
        elif ! is_locked "$app"; then remember_removed "$app"; fi
    done
}

# Arch Control, the optional graphical front end (ui/). Only offered with a desktop.
ask_ui() {
    INSTALL_UI=no UI_DECLINED=no
    [[ $DESKTOP != None* ]] || return 0
    echo
    if ask_yes_no install_ui "Install Arch Control, a small app for the health check, updates, apps and desktops?" no; then
        INSTALL_UI=yes
    elif answered install_ui || [[ $UNATTENDED == no ]]; then
        UI_DECLINED=yes
    fi
}

# Downloaded from this release (install-ui.sh). A failure only warns.
setup_ui() {
    local repo=()
    if [[ $UI_DECLINED == yes ]]; then
        # arch-tools update then does not ask again.
        install -d "$TARGET/etc/arch-installer"
        echo "Declined at install. To add it: arch-tools --install-ui" > "$TARGET/etc/arch-installer/no-ui"
    fi
    [[ $INSTALL_UI == yes ]] || return 0
    if answered update_repo; then repo=(--repo "${ANSWERS[update_repo]}"); fi
    bash "$HERE/lib/install-ui.sh" --target "$TARGET" "${repo[@]}" \
        || echo "Warning: Arch Control was not installed. Later, on the new system: arch-tools --install-ui"
}

has_app() { [[ ",$APPS," == *",$1,"* ]]; }

is_gaming() {
    local app
    for app in "${GAMING_APPS[@]}"; do
        if has_app "$app"; then return 0; fi
    done
    return 1
}

# VKB sticks (vendor 231d) need their own rule: Wine reads them through hidraw, which is
# root-only. An existing file is left alone. On a running system (arch-apps) udev is reloaded.
setup_controller_rules() {
    local rules=$TARGET/etc/udev/rules.d/50-vkb.rules
    [[ ! -e $rules ]] || return 0
    echo 'KERNEL=="hidraw*", ATTRS{idVendor}=="231d", MODE="0660", TAG+="uaccess"' > "$rules"
    echo "Added the VKB joystick udev rule."
    if [[ -z $TARGET ]]; then
        udevadm control --reload && udevadm trigger --subsystem-match=hidraw \
            || echo "Warning: udev was not reloaded. Reboot to apply the rule."
    fi
}

# What games need from the system, as on a working gaming install: more memory maps than the
# kernel default (Star Citizen asks for 16777216, the default is 1048576), /dev/uinput for
# Steam Input and remappers, and the user in the groups that own GPU and input devices.
# Controller udev rules come with steam-devices, and ntsync with ntsync-autoload.
setup_gaming_system() {
    is_gaming || return 0
    echo 'vm.max_map_count = 16777216' > "$TARGET/etc/sysctl.d/80-gaming.conf"
    echo uinput > "$TARGET/etc/modules-load.d/uinput.conf"
    setup_controller_rules
    arch-chroot "$TARGET" usermod -aG video,render,input "$USER_NAME"
    setup_sunshine
}

# OpenRazer's udev rule gives Razer devices to the openrazer group, which its package creates.
# Checks the package, not the choice: polychromatic brings the daemon as a dependency.
setup_razer() {
    arch-chroot "$TARGET" pacman -Q openrazer-daemon >/dev/null 2>&1 || return 0
    arch-chroot "$TARGET" usermod -aG openrazer "$USER_NAME"
}

# Brave Origin (the slim, free Brave) is the default browser for every user of a new install. It is
# the system default (/etc/xdg/mimeapps.list); a user's own ~/.config/mimeapps.list, such as one in
# a kept home, still wins. Only the installer does this: arch-apps never changes a default browser.
setup_default_browser() {
    local list=$TARGET/etc/xdg/mimeapps.list type
    [[ -f $TARGET/usr/share/applications/brave-origin.desktop ]] || return 0
    if [[ -e $list ]]; then
        echo "Note: $list exists, so the default browser was left as it is."
        return 0
    fi
    install -d "$TARGET/etc/xdg"
    {
        echo '[Default Applications]'
        for type in text/html application/xhtml+xml x-scheme-handler/http x-scheme-handler/https x-scheme-handler/about x-scheme-handler/unknown; do
            echo "$type=brave-origin.desktop"
        done
    } > "$list"
    echo "Default browser: Brave Origin."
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

# NZBGet runs as your user, not as the package's system service (nothing creates its account or
# config). The first start copies the stock config with the web page open to this PC only, since
# its default password is public. An existing ~/.config/nzbget.conf is never changed.
setup_nzbget() {
    has_app nzbget || return 0
    install -d "$TARGET/etc/systemd/user"
    printf '%s\n' '[Unit]' 'Description=NZBGet (web page on http://localhost:6789)' '' '[Service]' \
        "ExecStartPre=/bin/sh -c 'test -f %h/.config/nzbget.conf || { mkdir -p %h/.config && sed s/^ControlIP=.*/ControlIP=127.0.0.1/ /usr/share/nzbget/nzbget.conf > %h/.config/nzbget.conf; }'" \
        'ExecStart=/usr/bin/nzbget -s -c %h/.config/nzbget.conf -o OutputMode=log -o WriteLog=none' \
        'Restart=on-failure' '' '[Install]' 'WantedBy=default.target' > "$TARGET/etc/systemd/user/nzbget.service"
    arch-chroot "$TARGET" systemctl --global enable nzbget.service \
        || echo "Warning: the NZBGet user service was not enabled."
}

# Installs repo packages in one go; if that fails (one missing or conflicting package fails the
# whole transaction), tries them one by one, so one bad package never costs the others. Only warns.
pacman_install_safe() {
    local pkg failed=()
    if arch-chroot "$TARGET" pacman -Sy --noconfirm --needed "$@"; then return 0; fi
    echo "Installing the packages one at a time instead ..."
    for pkg in "$@"; do
        if ! arch-chroot "$TARGET" pacman -S --noconfirm --needed "$pkg"; then failed+=("$pkg"); fi
    done
    if ((${#failed[@]})); then echo "Warning: ${failed[*]} was not installed. Later: pacman -S ${failed[*]}"; fi
    return 0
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
    enable_multilib
    pacman_install_safe "${pkgs[@]}"
    setup_nzbget
    check_nvidia_module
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
        # zswap, on by default, would catch pages before they reach zram.
        echo 'w /sys/module/zswap/parameters/enabled - - - - N' > "$TARGET/etc/tmpfiles.d/arch-zram.conf"
    fi
    ((${#services[@]})) && enable_units "${services[@]}"
    return 0
}

# AUR applications, as the new user (paru is already built). Failure only warns.
# AUR packages are installed one at a time, each retried once: one broken or flaky build (a
# network timeout in a package's own checks, say) must not take the others down with it, because
# paru stops the whole transaction when a single build fails. Failures are warnings.
aur_install_each() {
    local pkg failed=() sudoers=$TARGET/etc/sudoers.d/99-aur-build made=no
    # paru runs sudo for pacman. In the new system the user has no sudo without a password yet, so
    # it is allowed for the build (setup_aur has its own copy; one made here is removed here).
    if [[ -n $TARGET && ! -e $sudoers ]]; then
        echo "$USER_NAME ALL=(ALL:ALL) NOPASSWD: ALL" > "$sudoers"
        chmod 440 "$sudoers"
        made=yes
    fi
    # Leaving the chroot kills gpg's daemons, and their locks then block the user's gpg for good:
    # they are stopped properly first. A lock left in a kept home is removed.
    local stop=""
    if [[ -n $TARGET ]]; then
        # shellcheck disable=SC2016 # expands in the chroot's shell
        stop='; rc=$?; gpgconf --kill all; exit $rc'
        rm -f "$TARGET/home/$USER_NAME/.gnupg/public-keys.d/"{pubring.db.lock,.\#lk*}
    fi
    for pkg in "$@"; do
        if arch-chroot "$TARGET" runuser -l "$USER_NAME" -c "paru -S --noconfirm --needed $pkg$stop"; then continue; fi
        echo "Retrying $pkg once ..."
        if ! arch-chroot "$TARGET" runuser -l "$USER_NAME" -c "paru -S --noconfirm --needed $pkg$stop"; then failed+=("$pkg"); fi
    done
    if [[ $made == yes ]]; then rm -f "$sudoers"; fi
    if ((${#failed[@]})); then echo "Warning: ${failed[*]} was not installed. Later: paru -S ${failed[*]}"; fi
    return 0
}

install_aur_apps() {
    local aur=() app words
    for app in ${APPS//,/ }; do
        if [[ -n ${APP_AUR[$app]:-} ]]; then
            read -ra words <<< "${APP_AUR[$app]}"
            aur+=("${words[@]}")
        fi
    done
    ((${#aur[@]})) || return 0
    aur_install_each "${aur[@]}"
    # Its daemon does the remapping. Enabled here: the unit only exists after the AUR build.
    if has_app input-remapper; then
        enable_units input-remapper.service
        if [[ -z $TARGET ]]; then
            systemctl start input-remapper.service || echo "Warning: input-remapper starts at the next boot."
        fi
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
        if [[ " ${xpkgs[*]}" == *" lib32-"* ]]; then enable_multilib; fi
        pacman_install_safe "${xpkgs[@]}"
    fi
    if [[ -n $xaur ]]; then
        local -a xa
        IFS=', ' read -r -a xa <<< "$xaur"
        aur_install_each "${xa[@]}"
    fi
    install_bundle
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
    [me.proton.Mail]="proton-mail proton-mail-bin"
    [com.vscodium.codium]="vscodium vscodium-bin"
    [net.davidotek.pupgui2]="protonup-qt protonup-qt"
)

# Flatpak is user-scope only: the Flathub remote is added for the user, never for the system.
# (Does nothing without a desktop, where flatpak is not installed.)
setup_flathub() {
    local url=https://dl.flathub.org/repo/flathub.flatpakrepo
    arch-chroot "$TARGET" pacman -Q flatpak >/dev/null 2>&1 || return 0
    # Arch's flatpak package ships a system-wide Flathub definition (remotes.d), which flatpak turns
    # into a system remote on first use. Never wanted here: drop it, and keep pacman from restoring it.
    rm -f "$TARGET/usr/share/flatpak/remotes.d/flathub.flatpakrepo"
    if ! grep -qs '^NoExtract.*flatpak/remotes.d/flathub' "$TARGET/etc/pacman.conf"; then
        sed -i '/^\[options\]/a NoExtract = usr/share/flatpak/remotes.d/flathub.flatpakrepo' "$TARGET/etc/pacman.conf"
    fi
    if arch-chroot "$TARGET" runuser -l "$USER_NAME" -c "flatpak remote-add --user --if-not-exists flathub $url"; then
        echo "Flathub added for $USER_NAME (user scope)."
    else
        echo "Warning: Flathub was not added. Later, as your user: flatpak remote-add --user --if-not-exists flathub $url"
    fi
}

# A kept home can hold user Flatpaks, and the native versions installed here read other folders.
# Nothing is deleted: a note in the home lists the apps that exist twice and what to do. An
# existing note is never overwritten.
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
        if arch-chroot "$TARGET" pacman -Q flatpak >/dev/null 2>&1; then
            echo "Flatpak is installed here, so both copies can start. The native versions keep their"
        else
            echo "Flatpak is not installed on this system, so the Flatpak copies cannot start. The native"
            echo "versions keep their"
        fi
        echo "settings in ~/.config, not in ~/.var/app, so old settings were not carried over."
        echo "Nothing was deleted. Pick one for each app:"
        echo
        echo "KEEP THE NATIVE VERSION and remove the Flatpak copy:"
        echo "  rm -rf ~/.local/share/flatpak/app/<id>"
        echo "  Your old settings stay in ~/.var/app/<id>. Copy what you want to the native app's"
        echo "  folder in ~/.config first, then delete ~/.var/app/<id> when you no longer need it."
        echo "  If no Flatpak apps are left, ~/.local/share/flatpak (the runtimes) can go too."
        echo
        echo "KEEP THE FLATPAK VERSION and remove the native one:"
        echo "  sudo pacman -S --needed flatpak   (if it is not installed)"
        echo "  sudo pacman -Rns <native package>"
        echo "  Flatpak must stay user-scope: use 'flatpak --user ...' only."
        echo
        echo "Delete this file when you are done; it is only written once."
    } > "$note"
    arch-chroot "$TARGET" chown "$USER_NAME:" "/home/$USER_NAME/FLATPAK-CONFLICTS.txt" || true
    echo "Note written to ~/FLATPAK-CONFLICTS.txt: some apps exist as Flatpak and native."
}
