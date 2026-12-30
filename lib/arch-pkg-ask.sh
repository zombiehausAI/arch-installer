#!/usr/bin/env bash
# Installed as arch-pkg-ask with Arch Control. The changes that ask for the password every time,
# even just after it was given: polkit has a rule of its own for this program.
#   arch-pkg-ask firewall-off
#   arch-pkg-ask udev-import NAME.rules BASE64
set -euo pipefail

case ${1:-} in
    firewall-off) (($# == 1)) && exec /usr/local/sbin/arch-firewall off ;;
    udev-import) (($# == 3)) && exec /usr/local/bin/arch-udev import "$2" "$3" ;;
esac
echo "Usage: arch-pkg-ask firewall-off | udev-import NAME.rules BASE64" >&2
exit 1
