#!/usr/bin/env bash
# Installed as arch-pkg-ask with Arch Control. The changes that ask for the password every time,
# even just after it was given: polkit has a rule of its own for this program.
#   arch-pkg-ask firewall-off
#   arch-pkg-ask udev-import NAME.rules BASE64
#   arch-pkg-ask timer-create NAME WHEN yes|no BASE64     a timer that runs as root
#   arch-pkg-ask disks add|remove|replace|mirror|storage|mount ...     (arch-disks, left running)
set -euo pipefail

# arch-disks gives a new storage disk to the person who asked for it.
if [[ ${PKEXEC_UID:-} =~ ^[0-9]+$ ]]; then
    SUDO_USER=$(id -un "$PKEXEC_UID")
    export SUDO_USER
fi

case ${1:-} in
    firewall-off) (($# == 1)) && exec /usr/local/sbin/arch-firewall off ;;
    udev-import) (($# == 3)) && exec /usr/local/bin/arch-udev import "$2" "$3" ;;
    timer-create) (($# == 5)) && exec /usr/local/bin/arch-timer create --system "$2" "$3" "$4" "$5" ;;
    disks)
        [[ ${2:-} =~ ^(add|remove|replace|mirror|storage|mount)$ ]] && exec /usr/local/sbin/arch-disks --background "${@:2}" ;;
esac
echo "Usage: arch-pkg-ask firewall-off | udev-import NAME.rules BASE64 | timer-create NAME WHEN yes|no BASE64 | disks ..." >&2
exit 1
