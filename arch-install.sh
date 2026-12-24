#!/usr/bin/env bash
# Arch Linux (KDE Plasma on Wayland) installer, run from a Fedora live USB. UEFI only.
# Finds existing /home data and offers to keep it. All questions come first.
# Run:  bash arch-install.sh
# shellcheck source-path=SCRIPTDIR
set -euo pipefail

HERE=$(dirname "$(readlink -f "$0")")
source "$HERE/lib/common.sh"
source "$HERE/lib/detect.sh"
source "$HERE/lib/disk.sh"
source "$HERE/lib/restore.sh"
source "$HERE/lib/system.sh"

main() {
    [[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
    # Keep the live session from sleeping halfway through.
    if [[ -z ${INHIBITED:-} ]] && command -v systemd-inhibit >/dev/null; then
        INHIBITED=1 exec systemd-inhibit --what=sleep:idle bash "$0" "$@"
    fi
    exec > >(tee -a "$LOG") 2>&1
    echo "arch-installer $(tr -d '[:space:]' < "$HERE/VERSION")"
    preflight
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
    confirm_plan
    if [[ $MODE == new ]]; then partition_new; fi
    build_system
    install_packages
    configure_system
    finish
}

main "$@"
