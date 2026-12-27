# Removing applications for "arch-apps --remove": what goes, what stays, and the list of removed
# apps that arch-apps then leaves alone. Sourced after apps.sh and desktop.sh.
# shellcheck shell=bash disable=SC2034

REMOVED_FILE=${REMOVED_FILE:-/etc/arch-installer/removed-apps}
# Needed to build AUR packages, so there is no removing them.
LOCKED_APPS=(git base-devel)

is_locked() { [[ " ${LOCKED_APPS[*]} " == *" $1 "* ]]; }
is_removed() { grep -qxF -- "$1" "$REMOVED_FILE" 2>/dev/null; }

remember_removed() { # remember_removed APP...
    local app
    install -d "${REMOVED_FILE%/*}"
    [[ -f $REMOVED_FILE ]] \
        || echo '# Apps you removed or left out. arch-apps skips them until you install them again (--only).' > "$REMOVED_FILE"
    for app in "$@"; do
        is_removed "$app" || echo "$app" >> "$REMOVED_FILE"
    done
}

forget_removed() { # forget_removed APP...
    local app
    [[ -f $REMOVED_FILE ]] || return 0
    for app in "$@"; do
        sed -i "/^$app\$/d" "$REMOVED_FILE"
    done
}

app_packages() { echo "${APP_REPO[$1]:-} ${APP_AUR[$1]:-}"; }

# Every package the base system or a desktop uses: an app never takes one of these with it.
protected_packages() {
    local desktop
    printf '%s\n' base linux linux-firmware sudo grub networkmanager polkit flatpak paru paru-bin git base-devel \
        "${BASE_EXTRAS[@]}"
    tr ',' ' ' <<< "${ANSWERS[extra_packages]:-}" | xargs -r printf '%s\n'
    for desktop in "${DESKTOPS[@]}"; do
        select_desktop_packages "$desktop"
        ((${#DESKTOP_PKGS[@]})) && printf '%s\n' "${DESKTOP_PKGS[@]}"
    done
    return 0
}

required_by() { LC_ALL=C pacman -Qi "$1" | sed -n 's/^Required By *: //p' | tr ' ' '\n' | grep -vx -e None -e '' || true; }

# plan_removal APP...: sets REMOVE_PKGS (the apps' own packages that can go) and KEPT (why the
# others stay). Dependencies are added by pacman -Rns.
plan_removal() {
    local app other pkg by changed protected
    local -A going=() kept=()
    protected=$(protected_packages)
    for app in "$@"; do
        for pkg in $(app_packages "$app"); do
            pacman -Qq "$pkg" >/dev/null 2>&1 || continue
            if grep -qxF -- "$pkg" <<< "$protected"; then kept[$pkg]="part of the system or a desktop"; continue; fi
            going[$pkg]=1
            for other in "${!APP_REPO[@]}" "${!APP_AUR[@]}"; do
                [[ " $* " != *" $other "* && " $(app_packages "$other") " == *" $pkg "* ]] || continue
                if is_installed "$other"; then kept[$pkg]="also used by $other"; unset "going[$pkg]"; fi
            done
        done
    done
    # Keeping one package can mean keeping what it needs, so repeat until nothing changes.
    changed=yes
    while [[ $changed == yes ]]; do
        changed=no
        for pkg in "${!going[@]}"; do
            # The driver goes as a whole or not at all: it provides virtual packages that other
            # drivers also provide, which only pacman can judge. It refuses if one is really needed.
            [[ $pkg != *nvidia* ]] || continue
            for by in $(required_by "$pkg"); do
                [[ -z ${going[$by]:-} ]] || continue
                kept[$pkg]="needed by $by"
                unset "going[$pkg]"
                changed=yes
                break
            done
        done
    done
    REMOVE_PKGS=("${!going[@]}")
    KEPT=()
    for pkg in "${!kept[@]}"; do KEPT+=("$pkg (${kept[$pkg]})"); done
    return 0
}

# An app whose main package has to stay, because another installed app needs it (perhaps through
# other packages), would not really be removed: stop and name that app.
check_blocked() { # check_blocked APP...
    local app other main by entry next seen
    for app in "$@"; do
        read -r -a next <<< "$(app_packages "$app")"
        main=${next[0]}
        if [[ " $(app_packages "$app") " == *" $app "* ]]; then main=$app; fi
        by=$main seen=" "
        while [[ $seen != *" $by "* ]]; do
            seen+="$by "
            next=()
            for entry in "${KEPT[@]}"; do
                if [[ $entry == "$by (needed by "* ]]; then next=("${entry##* }"); break; fi
            done
            ((${#next[@]})) || break
            by=${next[0]%)}
            for other in "${!APP_REPO[@]}" "${!APP_AUR[@]}"; do
                if [[ " $* " != *" $other "* && " $(app_packages "$other") " == *" $by "* ]] && is_installed "$other"; then
                    die "$app is needed by $other. Remove both ($other and $app) together, or neither. Nothing was changed."
                fi
            done
        done
    done
}

removal_warnings() { # removal_warnings APP...
    local app
    for app in "$@"; do
        case $app in
            brave) echo "brave: it is the default browser. Choose another one in your desktop's settings." ;;
            steam | lutris | wine) echo "$app: games and Windows programs installed with it stay on disk but will not start." ;;
            sunshine) echo "sunshine: other devices can no longer stream from this PC; its firewall ports are closed." ;;
            nvidia) echo "nvidia: the card goes back to the slower nouveau driver after a restart." ;;
            nzbget) echo "nzbget: downloads stop. Your files and ~/.config/nzbget.conf are kept." ;;
            input-remapper) echo "input-remapper: your remapped keys and buttons go back to normal." ;;
            openrazer) echo "openrazer: Razer lighting and macro settings stop working." ;;
            btrbk) echo "btrbk: any backups it makes on a schedule stop." ;;
            nftables) echo "nftables: firewall rules you wrote for it stop applying (ufw is not affected)." ;;
        esac
    done
    echo "Settings and files in your home folder are kept."
}

# Undoes what installing an app set up outside its packages. Before pacman: services.
stop_app_services() { # stop_app_services APP...
    local app
    for app in "$@"; do
        if [[ -n ${APP_SERVICE[$app]:-} ]]; then systemctl disable --now "${APP_SERVICE[$app]}" >/dev/null 2>&1 || true; fi
        if [[ $app == input-remapper ]]; then systemctl disable --now input-remapper.service >/dev/null 2>&1 || true; fi
        if [[ $app == nzbget ]]; then
            if [[ -n ${SUDO_USER:-} ]]; then systemctl --user -M "$SUDO_USER@" stop nzbget.service >/dev/null 2>&1 || true; fi
            systemctl --global disable nzbget.service >/dev/null 2>&1 || true
        fi
        if [[ $app == sunshine ]]; then systemctl --global disable sunshine.service >/dev/null 2>&1 || true; fi
    done
}

clean_app_setup() { # clean_app_setup APP...
    local app rule list=/etc/xdg/mimeapps.list
    for app in "$@"; do
        case $app in
            nzbget) rm -f /etc/systemd/user/nzbget.service ;;
            obs) rm -f /etc/modules-load.d/v4l2loopback.conf /etc/modprobe.d/v4l2loopback.conf ;;
            zram-generator) rm -f /etc/systemd/zram-generator.conf /etc/tmpfiles.d/arch-zram.conf ;;
            sunshine)
                for rule in 47984/tcp 47989/tcp 47990/tcp 48010/tcp 47998:48000/udp 48002/udp 48010/udp; do
                    ufw delete allow "$rule" >/dev/null 2>&1 || true
                done
                systemctl disable arch-firewall-sunshine.service >/dev/null 2>&1 || true
                rm -f /etc/systemd/system/arch-firewall-sunshine.service ;;
            brave)
                # Only the installer's own file: every entry in it names Brave Origin.
                if [[ -f $list ]] && ! grep -v -e '^\[Default Applications\]$' -e '=brave-origin.desktop$' "$list" | grep -q .; then
                    rm -f "$list"
                fi ;;
            linux-lts | linux-zen) grub-mkconfig -o /boot/grub/grub.cfg || echo "Warning: run grub-mkconfig -o /boot/grub/grub.cfg" ;;
        esac
    done
}

# remove_apps ASSUME_YES APP...: shows everything that will go, asks, removes and remembers.
# With "preview" it only shows.
remove_apps() {
    local assume_yes=$1 app answer all=""
    shift
    for app in "$@"; do
        is_locked "$app" && die "$app cannot be removed: the AUR needs it."
        if [[ $app == linux-* && $(uname -r) == *-"${app#linux-}"* ]]; then
            die "$app is the kernel that is running. Restart with another kernel first."
        fi
    done
    plan_removal "$@"
    check_blocked "$@"
    if ((${#REMOVE_PKGS[@]})); then
        all=$(pacman -Rs --print --print-format '%n %v' "${REMOVE_PKGS[@]}") \
            || die "pacman cannot remove these (see above). Nothing was changed."
        echo "These packages will be UNINSTALLED, with the dependencies nothing else needs:"
        sort <<< "$all" | sed 's/^/    /'
    else
        echo "No packages will be uninstalled."
    fi
    if ((${#KEPT[@]})); then
        echo "Staying installed:"
        printf '%s\n' "${KEPT[@]}" | sort | sed 's/^/    /'
    fi
    echo "Warnings:"
    removal_warnings "$@" | sed 's/^/    /'
    echo "arch-apps will not install these again until you ask: $*"
    [[ $assume_yes != preview ]] || return 0
    if [[ $assume_yes == no ]]; then
        read -rp "Continue? [y/N]: " answer
        [[ $answer =~ ^[Yy] ]] || { echo "Nothing was changed."; return 0; }
    fi
    if ((${#REMOVE_PKGS[@]})); then
        stop_app_services "$@"
        pacman -Rns --noconfirm "${REMOVE_PKGS[@]}" || die "The removal failed."
    fi
    clean_app_setup "$@"
    remember_removed "$@"
    echo "Done. To get one back: arch-apps --only NAME"
}
