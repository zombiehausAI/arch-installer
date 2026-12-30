#!/usr/bin/env bash
# Installed as arch-apps. Installs the default applications you are missing, using the lists of
# the release it came from, or your own from a defaults.conf (/etc/arch-installer/defaults.conf
# wins), including extra_packages and extra_aur. To get a newer release's defaults, unpack that release and run
# its lib/arch-apps.sh instead. It updates the system first (a partial upgrade is not safe on Arch).
#   arch-apps [--list] [--yes] [--only app,app]   (--only: those apps, defaults or not)
#   arch-apps --remove app,app   (uninstalls them with their unused dependencies; they are then
#                                 skipped until installed again with --only)
#   arch-apps --remember app,app   (records apps as removed; arch-pkg uses it)
#   arch-apps --status   (every app as "name installed default removed locked category", tab separated)
# For Arch Control, which installs the packages itself after showing them:
#   arch-apps --packages app,app           the missing packages, "repo NAME" or "aur NAME"
#   arch-apps --contents                   every app as "name repo-packages aur-packages"
#   arch-apps --setup app,app              sets the apps up once their packages are installed
#   arch-apps --remove app,app --preview   shows what --remove would do, and changes nothing
set -euo pipefail

# --status, --packages, --contents and --preview only read, so they need no sudo.
reads=no
if [[ ${1:-} == --status || ${1:-} == --packages || ${1:-} == --contents || " $* " == *" --preview "* ]]; then reads=yes; fi
[[ $EUID -eq 0 || $reads == yes ]] || exec sudo bash "$0" "$@"
HERE=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
LISTS=""
for f in "$HERE/apps.sh" /usr/local/lib/arch-installer/apps.sh; do
    if [[ -f $f ]]; then LISTS=$f; break; fi
done
[[ -n $LISTS ]] || { echo "Cannot find apps.sh (the application lists)."; exit 1; }
die() { echo "ERROR: $*" >&2; exit 1; }
# defaults.conf sits next to the lists when installed, and one folder up in an unpacked release.
DIR=${LISTS%/*}
RELEASE_DEFAULTS=$DIR/defaults.conf
if [[ $DIR == */lib && ! -f $RELEASE_DEFAULTS ]]; then RELEASE_DEFAULTS=${DIR%/lib}/defaults.conf; fi
USER_NAME=${SUDO_USER:-}
[[ $reads == yes || ( -n $USER_NAME && $USER_NAME != root ) ]] || { echo "Run this as your normal user (it uses sudo)."; exit 1; }
list_only=no assume_yes=no only="" status=no contents=no remove="" packages="" setup="" remember=""
while (($#)); do
    case $1 in
        --list) list_only=yes ;;
        --status) status=yes ;;
        --contents) contents=yes ;;
        --packages) packages=${2:-}; [[ -n $packages ]] || { echo "--packages needs app names."; exit 1; }; shift ;;
        --setup) setup=${2:-}; [[ -n $setup ]] || { echo "--setup needs app names."; exit 1; }; shift ;;
        --remember) remember=${2:-}; [[ -n $remember ]] || { echo "--remember needs app names."; exit 1; }; shift ;;
        --preview) assume_yes=preview ;;
        --remove) remove=${2:-}; [[ -n $remove ]] || { echo "--remove needs app names."; exit 1; }; shift ;;
        --yes|-y) assume_yes=yes ;;
        --only) only=${2:-}; shift ;;
        *) echo "Usage: arch-apps [--list] [--yes] [--only app,app] [--remove app,app]"; exit 1 ;;
    esac
    shift
done

# apps.sh installs into $TARGET through arch-chroot; here the target is this running system.
# shellcheck disable=SC2034  # used by the sourced functions
TARGET=""
# shellcheck source=/dev/null
source "$DIR/defaults.sh"
# shellcheck source=/dev/null
source "$LISTS"
for f in hyprland.sh desktop.sh remove-apps.sh nvidia.sh; do
    # shellcheck source=/dev/null
    source "$DIR/$f"
done
load_defaults /etc/arch-installer/defaults.conf "$RELEASE_DEFAULTS"
apply_default_apps
arch-chroot() {
    shift
    if [[ ${1:-} == pacman && ${2:-} == -Sy ]]; then set -- pacman -Syu "${@:3}"; fi
    "$@"
}
enable_units() {
    local unit
    for unit in "$@"; do
        systemctl enable "$unit" >/dev/null 2>&1 || echo "Warning: could not enable $unit"
    done
}

defaults=$DEFAULT_APPS
if [[ $(systemctl get-default) != graphical.target ]]; then defaults=$DEFAULT_APPS_CONSOLE; fi
if [[ -n $only ]]; then defaults=$only; fi
is_installed() { # is_installed APP: every one of its packages is there
    local pkg pkgs
    read -ra pkgs <<< "${APP_REPO[$1]:-} ${APP_AUR[$1]:-}"
    for pkg in "${pkgs[@]}"; do pacman -Qq "$pkg" >/dev/null 2>&1 || return 1; done
}
if [[ $status == yes ]]; then
    for app in $(printf '%s\n' "${!APP_REPO[@]}" "${!APP_AUR[@]}" | sort -u); do
        here=no standard=no
        app_available "$app" || is_installed "$app" || continue
        if is_installed "$app"; then here=yes; fi
        if [[ ,$defaults, == *",$app,"* ]]; then standard=yes; fi
        gone=no locked=no
        if is_removed "$app"; then gone=yes; fi
        if is_locked "$app"; then locked=yes; fi
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$app" "$here" "$standard" "$gone" "$locked" "${APP_CATEGORY[$app]:-Other}"
    done
    exit 0
fi
if [[ $contents == yes ]]; then
    for app in $(printf '%s\n' "${!APP_REPO[@]}" "${!APP_AUR[@]}" | sort -u); do
        printf '%s\t%s\t%s\n' "$app" "${APP_REPO[$app]:-}" "${APP_AUR[$app]:-}"
    done
    exit 0
fi
for app in ${packages//,/ } ${setup//,/ } ${remember//,/ }; do
    [[ -n ${APP_REPO[$app]:-}${APP_AUR[$app]:-} ]] || die "Unknown application: $app"
done
if [[ -n $remember ]]; then
    # shellcheck disable=SC2086  # a word per app
    remember_removed ${remember//,/ }
    exit 0
fi
if [[ -n $packages ]]; then
    for app in ${packages//,/ }; do
        app_available "$app" || die "$app: no NVIDIA card its driver supports."
        for kind in repo aur; do
            if [[ $kind == repo ]]; then read -ra words <<< "${APP_REPO[$app]:-}"; else read -ra words <<< "${APP_AUR[$app]:-}"; fi
            for pkg in "${words[@]}"; do
                pacman -Qq "$pkg" >/dev/null 2>&1 || echo "$kind $pkg"
            done
        done
    done
    exit 0
fi
if [[ -n $setup ]]; then
    for app in ${setup//,/ }; do
        is_installed "$app" || die "$app is not installed, so it was not set up."
    done
    # The packages are there already: only what installing an app sets up is left to do.
    # shellcheck disable=SC2329  # called by install_repo_apps and install_aur_apps
    pacman_install_safe() { :; }
    # shellcheck disable=SC2329
    aur_install_each() { :; }
    APPS=$setup
    # shellcheck disable=SC2086  # a word per app
    forget_removed ${setup//,/ }
    install_repo_apps
    install_aur_apps
    setup_gaming_system
    setup_razer
    echo "Set up: ${setup//,/ }. Log out and back in if new groups apply."
    exit 0
fi
if [[ -n $remove ]]; then
    for app in ${remove//,/ }; do
        [[ -n ${APP_REPO[$app]:-}${APP_AUR[$app]:-} ]] || die "Unknown application: $app"
    done
    # shellcheck disable=SC2086  # a word per app
    remove_apps "$assume_yes" ${remove//,/ }
    exit 0
fi
for app in ${defaults//,/ }; do
    [[ -n ${APP_REPO[$app]:-}${APP_AUR[$app]:-} ]] || { echo "Unknown application: $app"; exit 1; }
done
missing=() skipped=() no_aur=()
for app in ${defaults//,/ }; do
    # An app you removed stays away, unless you name it with --only.
    if ! app_available "$app"; then echo "Skipping $app: no NVIDIA card its driver supports."; continue; fi
    if [[ -z $only ]] && is_removed "$app"; then skipped+=("$app"); continue; fi
    is_installed "$app" && continue
    if [[ -e /etc/arch-installer/no-aur && -n ${APP_AUR[$app]:-} ]]; then no_aur+=("$app"); continue; fi
    missing+=("$app")
done
if ((${#no_aur[@]})); then echo "Skipping the apps that need the AUR, which is turned off: ${no_aur[*]}"; fi
if ((${#skipped[@]})); then echo "Skipping the apps you removed: ${skipped[*]}"; fi
# Your own packages from the defaults files (not with --only). A name may also be a group.
installed() { pacman -Qq "$1" >/dev/null 2>&1 || [[ -n $(pacman -Qgq "$1" 2>/dev/null) ]]; }
xrepo=() xaur=()
if [[ -z $only ]]; then
    read -ra words <<< "$(tr ',' ' ' <<< "${ANSWERS[extra_packages]:-}")"
    for pkg in "${words[@]}"; do installed "$pkg" || xrepo+=("$pkg"); done
    read -ra words <<< "$(tr ',' ' ' <<< "${ANSWERS[extra_aur]:-}")"
    if [[ -e /etc/arch-installer/no-aur ]]; then words=(); fi
    for pkg in "${words[@]}"; do installed "$pkg" || xaur+=("$pkg"); done
fi
# A gaming system gets the controller rules even when no application is missing.
if [[ $list_only == no ]] && { pacman -Qq steam >/dev/null 2>&1 || pacman -Qq wine >/dev/null 2>&1 \
    || pacman -Qq lutris >/dev/null 2>&1; }; then
    setup_controller_rules
fi
# Flatpak comes with every desktop; with Flathub for this user only (never system-wide).
need_flatpak=no
if [[ -z $only && $(systemctl get-default) == graphical.target ]]; then
    if ! pacman -Qq flatpak >/dev/null 2>&1 \
        || ! runuser -u "$USER_NAME" -- flatpak remote-list --user 2>/dev/null | grep '^flathub' >/dev/null; then
        need_flatpak=yes
        missing+=(flatpak)
    fi
fi
wanted=("${missing[@]}" "${xrepo[@]}" "${xaur[@]}")
# Asking for an app by name takes it off the removed list.
# shellcheck disable=SC2086  # a word per app
unremove() { if [[ -n $only && $list_only == no ]]; then forget_removed ${only//,/ }; fi; }
if ((${#wanted[@]} == 0)); then unremove; echo "Every default application is installed."; exit 0; fi
echo "Default applications that are not installed: ${wanted[*]}"
[[ $list_only == no ]] || exit 0
if [[ $assume_yes == no ]]; then
    read -rp "Update the system and install them? [Y/n]: " answer
    [[ ${answer:-y} =~ ^[Yy] ]] || exit 0
fi
unremove
# shellcheck disable=SC2034  # read by has_app in the sourced functions
APPS=$(IFS=,; echo "${missing[*]}")
if [[ $need_flatpak == yes ]]; then
    pacman -S --needed --noconfirm flatpak
    setup_flathub
    mapfile -t missing < <(printf '%s\n' "${missing[@]}" | grep -vx flatpak || true)
fi
install_repo_apps
if ((${#xrepo[@]})); then
    if [[ " ${xrepo[*]}" == *" lib32-"* ]]; then enable_multilib; fi
    pacman_install_safe "${xrepo[@]}"
fi
if [[ -n $(for app in "${missing[@]}"; do echo "${APP_AUR[$app]:-}"; done | tr -d '[:space:]') ]]; then
    command -v paru >/dev/null || { echo "paru is not installed, so the AUR applications were skipped."; exit 1; }
    install_aur_apps
fi
if ((${#xaur[@]})); then
    command -v paru >/dev/null || die "paru is not installed, so your AUR packages were skipped."
    aur_install_each "${xaur[@]}"
fi
setup_gaming_system
setup_razer
echo "Done. Log out and back in so new groups apply, then run arch-doctor to check the system."
