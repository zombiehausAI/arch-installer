#!/usr/bin/env bash
# Installed as arch-timer. Runs a command on a schedule, with a systemd timer of yours (--user)
# or of the system (--system, run as root). Arch Control's Timers tab uses it, and so can you.
#   arch-timer list --user|--system
#   arch-timer show --user|--system NAME.timer            its unit files and last log lines
#   arch-timer preview --user|--system NAME WHEN yes|no BASE64
#   arch-timer create  --user|--system NAME WHEN yes|no BASE64
#       WHEN: calendar:EXPR (systemd's OnCalendar) or boot:MINUTES; yes: run a missed one later;
#       BASE64: the command, run by bash
#   arch-timer run|enable|disable|remove --user|--system NAME.timer
# Only timers made here (arch-timer-NAME) are removed; the others are listed to be seen.
set -euo pipefail

die() { echo "ERROR: $*" >&2; exit 1; }
usage="Usage: arch-timer list|show|preview|create|run|enable|disable|remove --user|--system ..."

request=${1:-} scope=${2:-}
[[ $scope == --user || $scope == --system ]] || die "$usage"
shift 2
if [[ $scope == --system ]]; then
    units=/etc/systemd/system scripts=/etc/arch-installer/timers
    if [[ $request == @(create|run|enable|disable|remove) && $EUID -ne 0 ]]; then
        exec sudo "$0" "$request" "$scope" "$@"
    fi
else
    config=${XDG_CONFIG_HOME:-${HOME:?}/.config}
    units=$config/systemd/user scripts=$config/arch-timer
    [[ $EUID -ne 0 ]] || die "Run your own timers without sudo."
fi
ctl() { systemctl "$scope" "$@"; }

check_unit() { [[ $1 =~ ^[A-Za-z0-9@_.\\:-]+\.timer$ && $1 != -* ]] || die "Not a timer: $1"; }
ours() { [[ $1 == arch-timer-*.timer && -f $units/$1 ]]; }

# name<TAB>state<TAB>enabled<TAB>next<TAB>last<TAB>made here
list() {
    local unit state enabled next last made
    while read -r unit; do
        [[ $unit == *.timer && $unit != *@.timer ]] || continue
        state="" enabled="" next="" last=""
        while IFS='=' read -r key value; do
            case $key in
                ActiveState) state=$value ;;
                UnitFileState) enabled=$value ;;
                NextElapseUSecRealtime) next=$value ;;
                LastTriggerUSec) last=$value ;;
            esac
        done < <(ctl show "$unit" -p ActiveState,UnitFileState,NextElapseUSecRealtime,LastTriggerUSec)
        made=no
        if ours "$unit"; then made=yes; fi
        printf 'timer\t%s\t%s\t%s\t%s\t%s\t%s\n' "$unit" "$state" "$enabled" "$next" "$last" "$made"
    done < <({ ctl list-unit-files --type=timer --no-legend --plain; ctl list-units --type=timer --all --no-legend --plain; } | awk '{print $1}' | sort -u)
}

# Sets NAME, WHEN, PERSIST and COMMAND from the arguments of preview and create.
read_request() {
    (($# == 4)) || die "$usage"
    NAME=$1 WHEN=$2 PERSIST=$3
    [[ $NAME =~ ^[a-z0-9][a-z0-9-]{0,30}$ ]] || die "A name is small letters, numbers and -, up to 31."
    [[ $PERSIST == @(yes|no) ]] || die "$usage"
    [[ $WHEN != *$'\n'* ]] || die "Not a schedule."
    case $WHEN in
        calendar:*) systemd-analyze calendar "${WHEN#calendar:}" >/dev/null 2>&1 || die "systemd does not understand: ${WHEN#calendar:}" ;;
        boot:*) [[ ${WHEN#boot:} =~ ^[1-9][0-9]{0,4}$ ]] || die "Minutes after startup: 1 or more." ;;
        *) die "$usage" ;;
    esac
    ((${#4} <= 44000)) || die "That command is too long."
    COMMAND=$(base64 -d <<< "$4") || die "Could not read the command."
    [[ -n ${COMMAND// /} ]] || die "There is no command."
}

# A system timer runs as root, so whoever can change its script becomes root.
check_script() {
    local file mode owner asker=0
    file=${COMMAND%%[[:space:]]*}
    [[ $scope == --system && $file == /* && -f $file ]] || return 0
    file=$(readlink -f "$file")
    if [[ ${PKEXEC_UID:-${SUDO_UID:-}} =~ ^[0-9]+$ ]]; then asker=${PKEXEC_UID:-$SUDO_UID}; fi
    owner=$(stat -c %u "$file") mode=$(stat -c %a "$file")
    ((owner == 0 || owner == asker)) || die "$file belongs to another user, who could then run anything as root."
    ((!(8#$mode & 8#022))) || die "$file can be changed by others, who could then run anything as root."
    if ((owner != 0)); then
        echo "Note: $file is yours, so anything running as you could change what root runs."
    fi
}

service_text() {
    printf '%s\n' '# Made by arch-timer' '[Unit]' "Description=$NAME (arch-timer)" '' '[Service]' 'Type=oneshot' \
        "ExecStart=/bin/bash $scripts/$NAME.sh"
}

timer_text() {
    printf '%s\n' '# Made by arch-timer' '[Unit]' "Description=$NAME (arch-timer)" '' '[Timer]'
    case $WHEN in
        calendar:*)
            echo "OnCalendar=${WHEN#calendar:}"
            if [[ $PERSIST == yes ]]; then echo "Persistent=true"; fi ;;
        boot:*) echo "$([[ $scope == --user ]] && echo OnStartupSec || echo OnBootSec)=${WHEN#boot:}min" ;;
    esac
    printf '%s\n' '' '[Install]' 'WantedBy=timers.target'
}

preview() {
    echo "# $scripts/$NAME.sh"
    printf '%s\n' "$COMMAND"
    printf '\n# %s\n' "$units/arch-timer-$NAME.service"
    service_text
    printf '\n# %s\n' "$units/arch-timer-$NAME.timer"
    timer_text
    if [[ $WHEN == calendar:* ]]; then
        echo
        systemd-analyze calendar "${WHEN#calendar:}" | grep -E 'Next elapse|From now' || true
    fi
}

create() {
    local unit=arch-timer-$NAME
    [[ ! -e $units/$unit.timer ]] || die "There is a timer named $NAME already. Remove it first."
    check_script
    install -d "$units" "$scripts"
    printf '%s\n' "$COMMAND" > "$scripts/$NAME.sh"
    chmod 700 "$scripts/$NAME.sh"
    service_text > "$units/$unit.service"
    timer_text > "$units/$unit.timer"
    ctl daemon-reload
    ctl enable --now "$unit.timer"
    echo "Created $unit.timer"
}

remove() {
    local base=${1%.timer}
    ours "$1" || die "$1 was not made here, so it is not removed."
    ctl disable --now "$1" || true
    rm -f "$units/$base.timer" "$units/$base.service" "$scripts/${base#arch-timer-}.sh"
    ctl daemon-reload
    echo "Removed $1"
}

case $request in
    list) (($# == 0)) || die "$usage"; list ;;
    preview) read_request "$@"; check_script; preview ;;
    create) read_request "$@"; create ;;
    show)
        (($# == 1)) || die "$usage"
        check_unit "$1"
        ctl cat "$1" "${1%.timer}.service" 2>/dev/null || ctl cat "$1"
        script=$scripts/${1%.timer}
        script=${script/\/arch-timer-/\/}.sh
        if ours "$1" && [[ -r $script ]]; then printf '\n# %s\n' "$script"; cat "$script"; fi
        printf '\n# Last log lines\n'
        journalctl "$scope" -u "${1%.timer}.service" -n 30 --no-pager 2>&1 || true ;;
    run) (($# == 1)) || die "$usage"; check_unit "$1"; ctl start --no-block "${1%.timer}.service"; echo "Started." ;;
    enable | disable) (($# == 1)) || die "$usage"; check_unit "$1"; ctl "$request" --now "$1"; echo "Done." ;;
    remove) (($# == 1)) || die "$usage"; check_unit "$1"; remove "$1" ;;
    *) die "$usage" ;;
esac
