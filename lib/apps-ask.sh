# The installer's questions about applications and Arch Control. The lists are in apps.sh.
# shellcheck shell=bash

show_app_choices() {
    echo
    echo "Applications and extras. Available:"
    echo "  browser, editor, media: brave (with brave-origin) vscodium vlc obs"
    echo "  chat and streaming: discord mumble moonlight sunshine (game streaming host)"
    echo "  games: steam wine dxvk game-libs lug-helper lutris gamescope gamemode mangohud protontricks"
    echo "         protonup-qt lact"
    echo "  Razer devices: openrazer (driver and daemon), polychromatic (settings app)"
    echo "  mail and downloads: proton-mail nzbget (Usenet downloader)"
    echo "  graphics: nvidia (experimental; only for GTX 16, RTX 20 and newer cards)"
    echo "  input devices: input-remapper (change what keys and buttons do)"
    echo "  tools: vulkan-tools btrbk base-devel git"
    echo "  system: linux-lts linux-zen zram-generator nftables"
    echo "  shell and tools: zsh tmux neovim btop ripgrep fastfetch"
    echo "  python: python312 (Python 3.12 next to the system Python, with uv)"
}

# What Enter does, and that typing a list replaces the recommended one.
explain_app_answer() {
    echo
    if [[ -n $1 ]]; then
        echo "Recommended set:"
        echo "${1//,/ }" | fold -s -w 72 | sed 's/^/  /'
        echo
        echo "Not sure? Press Enter to install the recommended set."
        echo "Or type your own list with commas (only those are installed), or none."
    else
        echo "Type a list with commas, or press Enter for none."
    fi
}

ask_apps() {
    local app default=$DEFAULT_APPS bad
    if [[ $DESKTOP == None* ]]; then default=$DEFAULT_APPS_CONSOLE; fi
    APPS=""
    # The window shows them as boxes.
    if ! window; then show_app_choices; fi
    if ! window && ! answered apps && [[ $UNATTENDED == no ]]; then explain_app_answer "$default"; fi
    while true; do
        if window && ! answered apps; then
            ask_apps_window "$default"
        else
            ask_text apps "Applications" "$default" "Enter = recommended set"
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
    echo "Applications to install: ${APPS:-none}" | sed 's/,/, /g' | fold -s -w 72
}

apps_plan_line() { echo "Applications: ${APPS:-none}" | sed 's/,/, /g' | fold -s -w 72; }

# The window shows the applications as boxes to tick: name|category for each.
ask_apps_window() {
    local app items=()
    while read -r app; do items+=("$app|${APP_CATEGORY[$app]:-Other}"); done \
        < <(printf '%s\n' "${!APP_REPO[@]}" "${!APP_AUR[@]}" | sort -u)
    ask_window multi apps "Applications" "$1" "${items[@]}"
    TEXT=$REPLY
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
