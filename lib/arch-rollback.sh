#!/usr/bin/env bash
# Installed as arch-rollback. Makes a snapper snapshot of / the new system, then rebuilds the
# boot menu. Without a number it lists the snapshots and asks.
#   arch-rollback [snapshot-number]
# You can also pick a snapshot in the GRUB menu (Esc at boot) to try it first, then run this
# from there to make it permanent.
set -euo pipefail

[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
command -v snapper >/dev/null || { echo "snapper is not installed; there are no snapshots to roll back to."; exit 1; }
number=${1:-}
if [[ -z $number ]]; then
    snapper -c root list
    read -rp "Snapshot number to roll back to: " number
fi
[[ $number =~ ^[0-9]+$ ]] || { echo "Not a snapshot number."; exit 1; }
read -rp "Roll back / to snapshot $number? A reboot is needed afterwards. [y/N]: " answer
[[ $answer =~ ^[Yy] ]] || exit 0
snapper -c root rollback "$number"
grub-mkconfig -o /boot/grub/grub.cfg
if command -v arch-sign-boot >/dev/null; then arch-sign-boot; fi
echo "Done. Reboot to use the restored system. /home is not changed."
