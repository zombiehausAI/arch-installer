#!/usr/bin/env bash
# Installed as arch-apps. Installs the default applications you are missing, using the lists of
# the release it came from, or your own from a defaults.conf (/etc/arch-installer/defaults.conf
# wins), including extra_packages and extra_aur. To get a newer release's defaults, unpack that release and run
# its lib/arch-apps.sh instead. It updates the system first (a partial upgrade is not safe on Arch).
#   arch-apps [--list] [--yes] [--only app,app]   (--only: those apps, defaults or not)
set -euo pipefail

[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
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
[[ -n $USER_NAME && $USER_NAME != root ]] || { echo "Run this as your normal user (it uses sudo)."; exit 1; }
list_only=no assume_yes=no only=""
while (($#)); do
    case $1 in
        --list) list_only=yes ;;
        --yes|-y) assume_yes=yes ;;
        --only) only=${2:-}; shift ;;
        *) echo "Usage: arch-apps [--list] [--yes] [--only app,app]"; exit 1 ;;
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
for app in ${defaults//,/ }; do
    [[ -n ${APP_REPO[$app]:-}${APP_AUR[$app]:-} ]] || { echo "Unknown application: $app"; exit 1; }
done
missing=()
for app in ${defaults//,/ }; do
    read -ra pkgs <<< "${APP_REPO[$app]:-} ${APP_AUR[$app]:-}"
    for pkg in "${pkgs[@]}"; do
        if ! pacman -Qq "$pkg" >/dev/null 2>&1; then missing+=("$app"); break; fi
    done
done
# Your own packages from the defaults files (not with --only). A name may also be a group.
installed() { pacman -Qq "$1" >/dev/null 2>&1 || [[ -n $(pacman -Qgq "$1" 2>/dev/null) ]]; }
xrepo=() xaur=()
if [[ -z $only ]]; then
    read -ra words <<< "$(tr ',' ' ' <<< "${ANSWERS[extra_packages]:-}")"
    for pkg in "${words[@]}"; do installed "$pkg" || xrepo+=("$pkg"); done
    read -ra words <<< "$(tr ',' ' ' <<< "${ANSWERS[extra_aur]:-}")"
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
if ((${#wanted[@]} == 0)); then echo "Every default application is installed."; exit 0; fi
echo "Default applications that are not installed: ${wanted[*]}"
[[ $list_only == no ]] || exit 0
if [[ $assume_yes == no ]]; then
    read -rp "Update the system and install them? [Y/n]: " answer
    [[ ${answer:-y} =~ ^[Yy] ]] || exit 0
fi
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
