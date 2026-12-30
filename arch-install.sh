#!/usr/bin/env bash
# Arch Linux (KDE Plasma on Wayland) installer, run from a Linux live USB (tested on Fedora). UEFI only.
# Finds existing /home data and offers to keep it. All questions come first.
# Run:  bash arch-install.sh
# shellcheck source-path=SCRIPTDIR
set -euo pipefail

HERE=$(dirname "$(readlink -f "$0")")
source "$HERE/lib/common.sh"
source "$HERE/lib/live.sh"
source "$HERE/lib/defaults.sh"
source "$HERE/lib/detect.sh"
source "$HERE/lib/disk.sh"
source "$HERE/lib/restore.sh"
source "$HERE/lib/backup.sh"
source "$HERE/lib/apps.sh"
source "$HERE/lib/apps-ask.sh"
source "$HERE/lib/remove-apps.sh"
source "$HERE/lib/nvidia.sh"
source "$HERE/lib/tuning.sh"
source "$HERE/lib/desktop.sh"
source "$HERE/lib/hyprland.sh"
source "$HERE/lib/boot.sh"
source "$HERE/lib/portable-disk.sh"
source "$HERE/lib/portable.sh"
source "$HERE/lib/portable-repair.sh"
source "$HERE/lib/system.sh"
source "$HERE/lib/gui.sh"
source "$HERE/lib/bundle.sh"

usage() {
    echo "Usage: bash arch-install.sh [--gui] [--portable | --repair] [--config FILE] [--unattended]"
    echo "  --gui           the same questions in a window (a live system with a desktop)"
    echo "  --portable      make a portable Arch drive on a USB drive"
    echo "  --repair        reinstall the system on a portable drive, keeping /home"
    echo "  --config FILE   answers for the questions (see arch-install.conf.example)"
    echo "  --unattended    never ask: every question needs an answer or a default"
}

# Folders outside the usual ones that the run reads from.
CONFIG_DIRS=()

parse_args() {
    while (($#)); do
        case $1 in
            --config)
                (($# >= 2)) || die "--config needs a file."
                load_answers "$2"
                CONFIG_DIRS+=("$(dirname "$(readlink -f "$2")")")
                shift 2 ;;
            --unattended) UNATTENDED=yes; shift ;;
            # What the window started by --gui runs; not for people.
            --ask-window) ASK_WINDOW=yes; shift ;;
            --portable) PORTABLE=yes; shift ;;
            --repair) PORTABLE=yes REPAIR=yes; shift ;;
            -h | --help) usage; exit 0 ;;
            *) usage; die "Unknown option: $1" ;;
        esac
    done
}

main() {
    # The window runs as your user and starts the installer as root itself.
    if [[ " $* " == *" --gui "* ]]; then
        run_gui "$@"
        return
    fi
    [[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
    # Keep the live session from sleeping halfway through.
    if [[ -z ${INHIBITED:-} ]] && command -v systemd-inhibit >/dev/null; then
        INHIBITED=1 exec systemd-inhibit --what=sleep:idle bash "$0" "$@"
    fi
    parse_args "$@"
    find_live_system
    if needs_bootstrap; then
        if answered post_install; then CONFIG_DIRS+=("$(dirname "$(readlink -f "${ANSWERS[post_install]}")")"); fi
        if answered bundle && [[ -f ${ANSWERS[bundle]} ]]; then CONFIG_DIRS+=("$(dirname "$(readlink -f "${ANSWERS[bundle]}")")"); fi
        run_in_bootstrap "${CONFIG_DIRS[@]}" -- "$@"
        return
    fi
    if window && [[ -z ${INSTALLER_ROUND:-} ]]; then
        ask_rounds "$@"
        return
    fi
    exec > >(tee -a "$LOG") 2>&1
    load_defaults "$HERE/defaults.conf"
    apply_default_apps
    if answered post_install && [[ ! -f ${ANSWERS[post_install]} ]]; then die "post_install file not found."; fi
    echo "arch-installer $(tr -d '[:space:]' < "$HERE/VERSION")"
    ask_portable
    preflight
    if portable; then
        portable_install
        return
    fi
    ask_secure_boot
    collect_shim
    find_homes
    if offer_restore; then return 0; fi
    offer_homes
    if [[ $MODE == keep ]]; then
        plan_keep
        if [[ $HOME_NEW == yes ]]; then ask_username; else pick_user; fi
    else
        plan_new
        ask_username
    fi
    ask_password
    load_previous
    ask_hostname
    ask_timezone
    ask_network
    ask_desktop
    ask_apps
    ask_nvidia
    ask_ui
    ask_home_snapshots
    ask_bundle
    ask_backup
    confirm_plan
    backup_old_system
    if [[ $MODE == new ]]; then partition_new; fi
    build_system
    install_packages
    configure_system
    finish
}

main "$@"
