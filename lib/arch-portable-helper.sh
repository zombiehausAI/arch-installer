#!/usr/bin/env bash
# Installed as arch-portable-helper with Arch Control: the root part of its Portable drive screen,
# through pkexec, which asks for the password every time (it erases a drive). It takes no
# options: the answers come as key=value lines on standard input, only the keys below, each
# checked. They become a config file only root can read, and the installer runs unattended.
# The installer's own rules decide which drive may be erased.
set -euo pipefail

LOG=/var/log/arch-portable.log
die() { echo "ERROR: $*" >&2; exit 1; }
(($# == 0)) || die "This takes its answers on standard input."

declare -A VALUE=()
while IFS= read -r line; do
    [[ $line == *=* ]] || die "Not a key=value line."
    key=${line%%=*} value=${line#*=}
    case $key in
        mode) [[ $value == @(build|repair) ]] ;;
        disk) [[ $value =~ ^/dev/sd[a-z]+$ ]] ;;
        portable_serial) [[ $value =~ ^[A-Za-z0-9._-]{4,40}$ ]] ;;
        username) [[ $value =~ ^[a-z_][a-z0-9_-]{0,31}$ && $value != root ]] ;;
        password_hash) [[ $value =~ ^\$6\$[./A-Za-z0-9]{1,16}\$[./A-Za-z0-9]{86}$ ]] ;;
        hostname) [[ $value =~ ^[A-Za-z0-9][A-Za-z0-9-]{0,62}$ ]] ;;
        timezone) [[ $value =~ ^[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*$ && -f /usr/share/zoneinfo/$value ]] ;;
        desktop) [[ $value == @("KDE Plasma"|GNOME|COSMIC|Xfce|Cinnamon|MATE|LXQt|Budgie|Hyprland) ]] ;;
        copy_network | install_ui | home_snapshots | remove_old | backup) [[ $value == @(yes|no) ]] ;;
        backup_folder) [[ $value == /* && -d $value ]] ;;
        bundle_aur) [[ $value == @(yes|no) ]] ;;
        # Names, not a path: nothing of the caller's choosing is read as root.
        bundle_packages) ((${#value} <= 100000)) && [[ $value =~ ^((aur:)?[A-Za-z0-9@_+][A-Za-z0-9@._+-]*,)*(aur:)?[A-Za-z0-9@_+][A-Za-z0-9@._+-]*$ ]] ;;
        *) die "Unknown key: $key" ;;
    esac || die "Not a usable value for $key."
    VALUE[$key]=$value
done
for key in mode disk portable_serial password_hash; do
    [[ -n ${VALUE[$key]:-} ]] || die "Missing: $key"
done

# A closed window must not stop the installer halfway: the pipe may break, tee carries on.
trap '' PIPE
conf=$(mktemp -d)
trap 'rm -rf "${conf:?}"' EXIT
if [[ -n ${VALUE[bundle_packages]:-} ]]; then
    tr ',' '\n' <<< "${VALUE[bundle_packages]}" > "$conf/bundle"
    VALUE[bundle]=$conf/bundle
    unset 'VALUE[bundle_packages]'
fi
for key in "${!VALUE[@]}"; do
    [[ $key == mode ]] || printf '%s=%s\n' "$key" "${VALUE[$key]}"
done > "$conf/answers.conf"
printf '%s\n' confirm=yes install_tools=yes >> "$conf/answers.conf"

export PATH=/usr/local/sbin:/usr/local/bin:/usr/bin:/usr/sbin:/bin:/sbin
echo "== $(date '+%F %T') ${VALUE[mode]} ${VALUE[disk]}" >> "$LOG"
/usr/local/bin/arch-portable "${VALUE[mode]}" --config "$conf/answers.conf" --unattended 2>&1 | tee -a -p "$LOG"
