#!/usr/bin/env bash
# Installed as arch-desktop. Adds another desktop environment, or removes one together with the
# packages only it needed. It uses the desktop lists of the release it came from (the same ones
# the installer uses). Your files, settings and every other desktop are left alone.
#   arch-desktop list
#   arch-desktop status   (each desktop as "name installed current", tab separated; for Arch Control)
#   arch-desktop contents (each desktop and its packages, groups expanded; for Arch Control)
#   arch-desktop add NAME [--login] [--yes]     NAME: kde gnome cosmic xfce cinnamon mate budgie lxqt hyprland
#   arch-desktop remove NAME [--yes]
#   arch-desktop add|remove NAME --preview   (shows what it would do, and changes nothing)
# --login makes the new desktop's login screen the one used from now on (the default only when
# the system has no login screen yet). Remove from a text console (Ctrl+Alt+F3), not from the
# desktop being removed.
set -euo pipefail

# status, contents and --preview only read, so they need no sudo.
[[ $EUID -eq 0 || ${1:-} == status || ${1:-} == contents || " $* " == *" --preview "* ]] || exec sudo bash "$0" "$@"
HERE=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
LIB=""
for d in "$HERE" /usr/local/lib/arch-installer; do
    if [[ -f $d/desktop.sh && -f $d/hyprland.sh ]]; then LIB=$d; break; fi
done
[[ -n $LIB ]] || { echo "Cannot find desktop.sh and hyprland.sh (the desktop lists)."; exit 1; }
USER_NAME=${SUDO_USER:-}
usage() { sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }
action=${1:-list}
name_arg=${2:-}
assume_yes=no switch_login=no preview=no noconfirm=()
shift $(($# > 1 ? 2 : $#))
while (($#)); do
    case $1 in
        --yes|-y) assume_yes=yes; noconfirm=(--noconfirm) ;;
        --login) switch_login=yes ;;
        --preview) preview=yes ;;
        *) usage ;;
    esac
    shift
done

# desktop.sh and hyprland.sh set things up in $TARGET through arch-chroot; here it is this system.
# shellcheck disable=SC2034  # used by the sourced functions
TARGET=""
# shellcheck source=/dev/null
source "$LIB/hyprland.sh"
# shellcheck source=/dev/null
source "$LIB/desktop.sh"
if [[ -f $LIB/apps.sh ]]; then
    # shellcheck source=/dev/null
    source "$LIB/apps.sh"
fi
arch-chroot() { shift; "$@"; }

confirm() {
    [[ $assume_yes == yes ]] && return 0
    local answer
    read -rp "$1 [y/N]: " answer
    [[ $answer =~ ^[Yy] ]]
}

# Turns "kde", "KDE Plasma" or "xfce" into the name in DESKTOPS.
resolve() {
    local want=${1,,} d
    for d in "${DESKTOPS[@]}"; do
        [[ $d == None* ]] && continue
        if [[ ${d,,} == "$want"* ]]; then echo "$d"; return 0; fi
    done
    echo "Unknown desktop: $1 (choose from: kde gnome cosmic xfce cinnamon mate budgie lxqt hyprland)" >&2
    return 1
}

installed() { # installed NAME: is the desktop there?
    local marker=${DESKTOP_MARKER[$1]}
    pacman -Qq "$marker" >/dev/null 2>&1 || [[ -n $(pacman -Qgq "$marker" 2>/dev/null) ]]
}

expand() { # package and group names -> package names
    local item members
    for item in "$@"; do
        members=$(pacman -Sgq "$item" 2>/dev/null || true)
        if [[ -n $members ]]; then echo "$members"; else echo "$item"; fi
    done | sort -u
}

# The enabled login screen's service name, or nothing when there is none.
current_dm() {
    local target
    target=$(readlink /etc/systemd/system/display-manager.service 2>/dev/null) || return 0
    basename "$target" .service
}

# Pairs "package requirer" for the packages left in remove[] (what pacman -Qi calls Required By).
requirers() {
    LC_ALL=C pacman -Qi "${remove[@]}" | awk '
        /^Name / {name = $3; req = 0; next}
        /^Required By/ {req = 1; sub(/^[^:]*: */, ""); n = split($0, a, / +/)
            for (i = 1; i <= n; i++) if (a[i] != "" && a[i] != "None") print name, a[i]; next}
        /^[A-Za-z]/ {req = 0}
        req && /^ / {n = split($0, a, / +/); for (i = 1; i <= n; i++) if (a[i] != "") print name, a[i]}'
}

# Takes out of remove[] every package that something staying installed still needs (pacman would
# refuse the whole removal), until nothing more changes. Kept ones are listed in kept_back[].
prune_required() {
    local changed=yes p r
    local -A inset=() drop=()
    kept_back=()
    while [[ $changed == yes ]] && ((${#remove[@]})); do
        changed=no inset=() drop=()
        for p in "${remove[@]}"; do inset[$p]=1; done
        while read -r p r; do
            if [[ -z ${inset[$r]:-} ]]; then drop[$p]=1; fi
        done < <(requirers)
        if ((${#drop[@]})); then
            changed=yes
            local next=()
            for p in "${remove[@]}"; do
                if [[ -n ${drop[$p]:-} ]]; then kept_back+=("$p"); else next+=("$p"); fi
            done
            remove=("${next[@]}")
        fi
    done
}

list_desktops() {
    local d dm
    dm=$(current_dm)
    for d in "${DESKTOPS[@]}"; do
        [[ $d == None* ]] && continue
        if installed "$d"; then echo "  installed  $d"; else echo "  -          $d"; fi
    done
    echo "Login screen: ${dm:-none (text console)}"
}

# "current" is the desktop of this session (from XDG_CURRENT_DESKTOP, such as "Budgie:GNOME").
status_desktops() {
    local d now key here current
    now=${XDG_CURRENT_DESKTOP:-}
    now=${now%%:*} now=${now#X-} now=${now,,}
    for d in "${DESKTOPS[@]}"; do
        [[ $d == None* ]] && continue
        key=${d%% *} here=no current=no
        if installed "$d"; then here=yes; fi
        if [[ ${key,,} == "$now" ]]; then current=yes; fi
        printf '%s\t%s\t%s\n' "$d" "$here" "$current"
    done
}

contents_desktops() {
    local d item
    local -A members=()
    # Every group at once: asking pacman for each package in turn takes seconds.
    while read -r item d; do members[$item]+=" $d"; done < <(pacman -Sgg 2>/dev/null)
    for d in "${DESKTOPS[@]}"; do
        [[ $d == None* ]] && continue
        select_desktop_packages "$d"
        printf '%s\t' "$d"
        # shellcheck disable=SC2086  # a group is a word for each of its packages
        for item in "${DESKTOP_PKGS[@]}"; do printf '%s ' ${members[$item]:-$item}; done
        printf '\n'
    done
}

add_desktop() {
    local d=$1 dm
    installed "$d" && { echo "$d is already installed."; exit 0; }
    select_desktop_packages "$d"
    local pkgs=("${DESKTOP_PKGS[@]}") new_dm=$DISPLAY_MANAGER
    dm=$(current_dm)
    echo "Adding $d: ${#pkgs[@]} packages (the system is updated first)."
    if [[ $preview == yes ]]; then
        echo "  ${pkgs[*]}"
        if [[ -z $dm || $switch_login == yes ]]; then echo "The login screen becomes $new_dm."; else echo "The login screen stays $dm."; fi
        exit 0
    fi
    confirm "Continue?" || exit 0
    pacman -Syu --needed "${noconfirm[@]}" "${pkgs[@]}"
    if declare -F setup_flathub >/dev/null && [[ -n $USER_NAME && $USER_NAME != root ]]; then setup_flathub; fi
    if ((${#DESKTOP_UNITS[@]})); then systemctl enable "${DESKTOP_UNITS[@]}" >/dev/null 2>&1 || echo "Warning: could not enable ${DESKTOP_UNITS[*]}"; fi
    DESKTOP=$d setup_desktop_extras
    if [[ $d == Hyprland ]]; then
        setup_hyprland
        if [[ -n $USER_NAME && $USER_NAME != root ]]; then install_hyprland_config; fi
    fi
    if [[ -z $dm || $switch_login == yes ]]; then
        systemctl enable --force "$new_dm.service" >/dev/null 2>&1 || systemctl enable --force "$new_dm"
        systemctl set-default graphical.target >/dev/null 2>&1
        echo "The login screen is now $new_dm. Reboot, or log out, to use it."
    else
        echo "The login screen stays $dm; pick $d in its session menu. (arch-desktop add $d --login switches it.)"
    fi
}

remove_desktop() {
    local d=$1 other dm own_dm
    installed "$d" || { echo "$d is not installed."; exit 0; }
    select_desktop_packages "$d"
    local want=("${DESKTOP_PKGS[@]}") own=$DISPLAY_MANAGER units=("${DESKTOP_UNITS[@]}") keep=() others=() remove=() p
    # Everything a desktop that stays needs is kept, and so is what every desktop shares.
    for other in "${DESKTOPS[@]}"; do
        [[ $other == None* || $other == "$d" ]] && continue
        if installed "$other"; then
            others+=("$other")
            select_desktop_packages "$other"
            keep+=("${DESKTOP_PKGS[@]}")
        fi
    done
    mapfile -t keep < <(expand "${keep[@]}" noto-fonts xdg-user-dirs virt-manager virt-viewer flatpak)
    declare -A kept=()
    for p in "${keep[@]}"; do kept[$p]=1; done
    while read -r p; do
        [[ -n $p ]] || continue
        pacman -Qq "$p" >/dev/null 2>&1 || continue
        if [[ -z ${kept[$p]:-} ]]; then remove+=("$p"); fi
    done < <(expand "${want[@]}")
    prune_required
    ((${#remove[@]})) || { echo "Nothing to remove for $d."; exit 0; }
    if ((${#kept_back[@]})); then echo "Kept, because other installed software needs them: ${kept_back[*]}"; fi
    echo "Removing $d: ${#remove[@]} packages, and the dependencies only they needed:"
    echo "  ${remove[*]}"
    if ((${#others[@]})); then echo "Kept: ${others[*]}"; else echo "No other desktop is installed: the system will boot to a text console."; fi
    echo "Your home folder, settings and files are not touched."
    [[ $preview == no ]] || exit 0
    confirm "Remove it? Do this from a text console, not from $d itself." || exit 0
    for p in "${units[@]}"; do
        if [[ -z ${kept[${p%.service}]:-} ]]; then systemctl disable "$p" >/dev/null 2>&1 || true; fi
    done
    dm=$(current_dm)
    own_dm=$own
    if [[ $dm == "$own_dm" ]]; then
        local shared=no
        for other in "${others[@]}"; do
            select_desktop_packages "$other"
            if [[ $DISPLAY_MANAGER == "$own_dm" ]]; then shared=yes; fi
        done
        if [[ $shared == no ]]; then
            systemctl disable "$own_dm.service" >/dev/null 2>&1 || true
            if ((${#others[@]})); then
                select_desktop_packages "${others[0]}"
                systemctl enable --force "$DISPLAY_MANAGER.service" >/dev/null 2>&1 || true
                echo "The login screen is now $DISPLAY_MANAGER."
            else
                systemctl set-default multi-user.target >/dev/null 2>&1
            fi
        fi
    fi
    pacman -Rns "${noconfirm[@]}" "${remove[@]}"
    case $d in
        Budgie) rm -f /etc/xdg/autostart/copyq.desktop ;;
        GNOME) rm -f /etc/dconf/db/local.d/00-arch-installer; dconf update 2>/dev/null || true ;;
        *) ;;
    esac
    echo "Done. Settings stay in your home folder (for example ~/.config); delete them yourself if you want."
}

case $action in
    list) list_desktops ;;
    status) status_desktops ;;
    contents) contents_desktops ;;
    add) [[ -n $name_arg ]] || usage; add_desktop "$(resolve "$name_arg")" ;;
    remove) [[ -n $name_arg ]] || usage; remove_desktop "$(resolve "$name_arg")" ;;
    *) usage ;;
esac
