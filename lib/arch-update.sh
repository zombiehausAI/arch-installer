#!/usr/bin/env bash
# Installed as arch-update. Shows the latest Arch news, refreshes mirrors, updates the system
# and AUR packages with paru (snap-pac snapshots around it; the boot files are re-signed by
# their hook), and cleans the package cache. Run it as your user.
set -euo pipefail

if [[ $EUID -eq 0 ]]; then echo "Run this as your user; it uses sudo when needed."; exit 1; fi
assume_yes=no
if [[ ${1:-} == -y ]]; then assume_yes=yes; fi

echo "Latest Arch news (read it: some updates need manual steps):"
curl -fsS --max-time 10 https://archlinux.org/feeds/news/ 2>/dev/null \
    | grep -o '<title>[^<]*</title>' | sed 's/<[^>]*>//g' | sed -n '2,6p' | sed 's/^/  - /' \
    || echo "  (could not fetch the news)"
if [[ $assume_yes == no ]]; then
    read -rp "Continue with the update? [Y/n]: " answer
    [[ ${answer:-y} =~ ^[Yy] ]] || exit 0
fi

echo "Refreshing mirrors..."
sudo systemctl start reflector.service || echo "(mirror refresh failed; continuing with the current list)"
echo "Updates waiting: $(checkupdates 2>/dev/null | wc -l)"
# arch-settings aur off: AUR packages are left as they are.
if command -v paru >/dev/null && [[ ! -e /etc/arch-installer/no-aur ]]; then paru -Syu; else sudo pacman -Syu; fi
sudo paccache -rk2 || echo "(paccache is not installed: pacman-contrib)"
if [[ -n $(systemctl --failed --no-legend) ]]; then
    echo "Failed units after the update:"
    systemctl --failed --no-legend
fi
# Clears the update notice (and the tray icon) once nothing is waiting.
if command -v arch-check-updates >/dev/null; then arch-check-updates >/dev/null 2>&1 || true; fi
echo "Done. Run arch-doctor to check the system."
