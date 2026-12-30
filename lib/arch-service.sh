#!/usr/bin/env bash
# Installed as arch-service. Lists, starts, stops and enables systemd services, yours (--user)
# or the system's (--system). Arch Control's Services tab uses it, and so can you.
#   arch-service list --user|--system
#   arch-service show --user|--system NAME.service     its unit file, state and last log lines
#   arch-service start|stop|restart|enable|disable --user|--system NAME.service
set -euo pipefail

die() { echo "ERROR: $*" >&2; exit 1; }
usage="Usage: arch-service list|show|start|stop|restart|enable|disable --user|--system [NAME.service]"

request=${1:-} scope=${2:-}
[[ $scope == --user || $scope == --system ]] || die "$usage"
shift 2
ctl() { systemctl "$scope" "$@"; }

# name<TAB>state<TAB>detail<TAB>enabled<TAB>description
list() {
    {
        ctl list-unit-files --type=service --no-legend --plain | awk '{print "file\t" $1 "\t" $2}'
        ctl list-units --type=service --all --no-legend --plain \
            | awk '{d = ""; for (i = 5; i <= NF; i++) d = d (i > 5 ? " " : "") $i; print "unit\t" $1 "\t" $2 "\t" $3 "\t" $4 "\t" d}'
    } | awk -F'\t' '
        $1 == "file" { enabled[$2] = $3; seen[$2] = 1 }
        $1 == "unit" && $3 != "not-found" { active[$2] = $4; sub_[$2] = $5; about[$2] = $6; seen[$2] = 1 }
        # A transient one is a running app, not a service anyone manages.
        END { for (name in seen) if (name !~ /@\.service$/ && enabled[name] != "transient")
            printf "service\t%s\t%s\t%s\t%s\t%s\n", name, (name in active ? active[name] : "inactive"), sub_[name], enabled[name], about[name] }
    ' | sort -t$'\t' -k2,2
}

check_unit() { [[ $1 =~ ^[A-Za-z0-9@_.\\:-]+\.service$ && $1 != -* ]] || die "Not a service: $1"; }

case $request in
    list) (($# == 0)) || die "$usage"; list ;;
    show)
        (($# == 1)) || die "$usage"
        check_unit "$1"
        ctl status "$1" --no-pager -n 40 2>&1 || true
        printf '\n'
        ctl cat "$1" 2>&1 || true ;;
    start | stop | restart | enable | disable)
        (($# == 1)) || die "$usage"
        check_unit "$1"
        if [[ $scope == --system && $EUID -ne 0 ]]; then exec sudo "$0" "$request" "$scope" "$1"; fi
        ctl "$request" "$1"
        echo "Done." ;;
    *) die "$usage" ;;
esac
