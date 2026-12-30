#!/usr/bin/env bash
# Installed as arch-settings. The system settings of Arch Control's Settings tab, which changes
# them through arch-pkg; you can use it too. "show" needs no root and prints "key<TAB>value".
#   arch-settings [show]
#   arch-settings mirrors set COUNTRY|all COUNT rate|age
#   arch-settings mirrors refresh
#   arch-settings mirrors weekly on|off
#   arch-settings cache clean [3|1|0]   how many versions of a package to keep (default 3)
#   arch-settings cache weekly on|off
#   arch-settings snapshots on|off NUMBER HOURLY DAILY   (on|off: hourly snapshots)
#   arch-settings multilib on|off                        (32-bit packages)
#   arch-settings aur on|off                             (off: these tools leave the AUR alone)
# A setting whose tool is not on this system is left out of "show".
set -euo pipefail

die() { echo "ERROR: $*" >&2; exit 1; }
usage="Usage: arch-settings [show] | mirrors set|refresh|weekly | cache clean|weekly | snapshots | multilib|aur on|off"
REFLECTOR=/etc/xdg/reflector/reflector.conf
MIRRORS=/etc/pacman.d/mirrorlist
SNAPPER=/etc/snapper/configs/root
PACMAN=/etc/pacman.conf
CACHE=/var/cache/pacman/pkg
NO_AUR=/etc/arch-installer/no-aur

enabled() { if systemctl is-enabled --quiet "$1" 2>/dev/null; then echo on; else echo off; fi; }
option() { sed -n "s/^$1[ =]\{1,\}//p" "$REFLECTOR" | head -n 1; }
# What keeping $1 versions would free, without removing anything.
would_free() {
    local out
    out=$(paccache -d -k "$1" 2>/dev/null) || out=""
    if [[ $out =~ saved:\ ([^\)]+)\) ]]; then echo "${BASH_REMATCH[1]}"; else echo nothing; fi
}
# Installed packages that are in no repository: the AUR ones.
foreign() { (pacman -Qqm 2>/dev/null || true) | paste -sd ' '; }
snapper_value() { sed -n "s/^$1=\"\(.*\)\"$/\1/p" "$SNAPPER"; }

show() {
    local country
    if command -v reflector >/dev/null && [[ -r $REFLECTOR ]]; then
        country=$(option --country)
        printf 'mirrors.country\t%s\n' "${country:-all}"
        printf 'mirrors.count\t%s\n' "$(option --latest)"
        printf 'mirrors.sort\t%s\n' "$(option --sort)"
        printf 'mirrors.weekly\t%s\n' "$(enabled reflector.timer)"
    fi
    sed -n 's/^Server *= *\([^$]*\).*/mirrors.server\t\1/p' "$MIRRORS" 2>/dev/null | head -n 10 || true
    if command -v paccache >/dev/null; then
        printf 'cache.weekly\t%s\n' "$(enabled paccache.timer)"
        printf 'cache.size\t%s\n' "$(du -sh "$CACHE" 2>/dev/null | cut -f1)"
        local keep
        for keep in 3 1 0; do printf 'cache.free%s\t%s\n' "$keep" "$(would_free "$keep")"; done
    fi
    if command -v snapper >/dev/null && [[ -r $SNAPPER ]]; then
        printf 'snapshots.hourly\t%s\n' "$([[ $(snapper_value TIMELINE_CREATE) == yes ]] && echo on || echo off)"
        printf 'snapshots.number\t%s\n' "$(snapper_value NUMBER_LIMIT)"
        printf 'snapshots.keephourly\t%s\n' "$(snapper_value TIMELINE_LIMIT_HOURLY)"
        printf 'snapshots.keepdaily\t%s\n' "$(snapper_value TIMELINE_LIMIT_DAILY)"
    fi
    if grep -q '^\[multilib\]' "$PACMAN"; then printf 'multilib\ton\n'; else printf 'multilib\toff\n'; fi
    if command -v paru >/dev/null; then
        printf 'aur\t%s\n' "$([[ -e $NO_AUR ]] && echo off || echo on)"
        # What would get no more updates with it off.
        printf 'aur.installed\t%s\n' "$(foreign)"
    fi
}

set_aur() {
    case $1 in
        on) rm -f "$NO_AUR" ;;
        off)
            install -d "${NO_AUR%/*}"
            echo "The AUR was turned off with: arch-settings aur off" > "$NO_AUR"
            local names
            names=$(foreign)
            echo "WARNING: nothing installed from the AUR will be updated unless you turn it back on."
            if [[ -n $names ]]; then echo "Not updated: $names"; fi ;;
        *) die "$usage" ;;
    esac
}

timer() { # timer UNIT on|off
    case $2 in
        on) systemctl enable --now "$1" ;;
        off) systemctl disable --now "$1" ;;
        *) die "$usage" ;;
    esac
}

set_mirrors() {
    local country=$1 count=$2 sort=$3 kept
    [[ $country == all || $country =~ ^[A-Z]{2}$ ]] || die "A country is two letters, or all."
    [[ $count =~ ^[1-9][0-9]?$ ]] || die "Choose 1 to 99 mirrors."
    [[ $sort == @(rate|age) ]] || die "Sort by rate or age."
    [[ -f $REFLECTOR ]] || die "There is no $REFLECTOR."
    # Anything else in the file stays.
    kept=$(grep -vE '^--(country|latest|sort)([ =]|$)' "$REFLECTOR") || kept=""
    {
        printf '%s\n' "$kept"
        if [[ $country != all ]]; then echo "--country $country"; fi
        printf '%s\n' "--latest $count" "--sort $sort"
    } > "$REFLECTOR"
}

# The old list stays unless the new one names a server.
refresh_mirrors() {
    new=$(mktemp)
    trap 'rm -f "${new:-}"' EXIT
    reflector "@$REFLECTOR" --save "$new" || die "Could not fetch the mirrors. The old list was kept."
    grep -q '^Server' "$new" || die "No mirror was found. The old list was kept."
    cp "$MIRRORS" "$MIRRORS.bak"
    install -m 644 "$new" "$MIRRORS"
    echo "Mirror list updated; the one before is in $MIRRORS.bak"
}

clean_cache() {
    [[ $1 == @(0|1|3) ]] || die "Keep 3, 1 or 0 versions."
    # Folders that interrupted downloads leave behind. Not while pacman is at work.
    if [[ ! -e /var/lib/pacman/db.lck ]]; then find "$CACHE" -maxdepth 1 -type d -name 'download-*' -exec rm -rf {} +; fi
    paccache -r -k "$1"
}

set_multilib() {
    case $1 in
        on)
            sed -i '/^#\[multilib\]/{s/^#//;n;s/^#//}' "$PACMAN"
            grep -q '^\[multilib\]' "$PACMAN" || die "$PACMAN has no multilib section to turn on."
            echo "On. Update the system once before installing 32-bit packages." ;;
        off)
            if grep -q '\[installed' <<< "$(pacman -Sl multilib 2>/dev/null)"; then
                die "Packages from multilib are installed (such as Steam). Remove them first."
            fi
            sed -i '/^\[multilib\]/{s/^/#/;n;s/^Include/#Include/}' "$PACMAN" ;;
        *) die "$usage" ;;
    esac
}

set_snapshots() {
    local hourly value
    case $1 in
        on) hourly=yes ;;
        off) hourly=no ;;
        *) die "$usage" ;;
    esac
    for value in "$2" "$3" "$4"; do
        [[ $value =~ ^[0-9]{1,3}$ ]] || die "Keep 0 to 999 snapshots."
    done
    snapper -c root set-config "TIMELINE_CREATE=$hourly" "NUMBER_LIMIT=$2" "TIMELINE_LIMIT_HOURLY=$3" "TIMELINE_LIMIT_DAILY=$4"
}

if [[ ${1:-show} == show ]]; then
    show
    exit 0
fi
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"
case "$1 ${2:-}" in
    "mirrors set") (($# == 5)) || die "$usage"; set_mirrors "$3" "$4" "$5" ;;
    "mirrors refresh") refresh_mirrors ;;
    "mirrors weekly") timer reflector.timer "${3:-}" ;;
    "cache clean") (($# <= 3)) || die "$usage"; clean_cache "${3:-3}" ;;
    "cache weekly") timer paccache.timer "${3:-}" ;;
    "snapshots on" | "snapshots off") (($# == 5)) || die "$usage"; set_snapshots "$2" "$3" "$4" "$5" ;;
    "multilib on" | "multilib off") set_multilib "$2" ;;
    "aur on" | "aur off") set_aur "$2" ;;
    *) die "$usage" ;;
esac
