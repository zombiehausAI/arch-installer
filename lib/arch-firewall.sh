#!/usr/bin/env bash
# Installed as arch-firewall. Opens and closes ports in ufw. Arch Control's Firewall tab calls
# it (through arch-pkg), and so can you.
#   arch-firewall [show]
#   arch-firewall on|off
#   arch-firewall open PORT tcp|udp|both [lan]   (PORT: 8080, or a range such as 8000:8010)
#   arch-firewall close RULE...                  (RULE as "show" prints it: 'allow 22/tcp')
#   arch-firewall service NAME on|off            (ssh kdeconnect sunshine steam samba mdns)
# Every change ends by printing what "show" prints.
set -euo pipefail

die() { echo "ERROR: $*" >&2; exit 1; }
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"

# The private networks that "local network only" means.
LAN=(192.168.0.0/16 10.0.0.0/8 172.16.0.0/12)
# name|who may connect|ports
SERVICES=(
    "ssh|any|22/tcp"
    "kdeconnect|lan|1714:1764/tcp 1714:1764/udp"
    "sunshine|any|47984/tcp 47989/tcp 47990/tcp 48010/tcp 47998:48000/udp 48002/udp 48010/udp"
    "steam|lan|27031:27036/udp 27036:27037/tcp"
    "samba|lan|137/udp 138/udp 139/tcp 445/tcp"
    "mdns|any|5353/udp"
)

# Another firewall that is running: two sets of rules would only confuse.
other_firewall() {
    local unit
    for unit in firewalld nftables; do
        if systemctl is-active --quiet "$unit" 2>/dev/null; then
            echo "$unit"
            return
        fi
    done
}

# The rules, one a line, as "ufw delete" takes them.
added() { ufw show added | sed -n "s/^ufw //p" | sed "s/ comment '.*'$//"; }

# Sets action, port, proto and scope from a rule; port is empty for one it cannot read.
parse_rule() {
    local rule=$1 net
    action=${rule%% *} port="" proto="" scope=""
    if [[ $rule =~ ^(allow|limit|deny|reject)\ ([0-9:,]+)(/(tcp|udp))?$ ]]; then
        port=${BASH_REMATCH[2]} proto=${BASH_REMATCH[4]:-both} scope=any
    elif [[ $rule =~ ^(allow|limit|deny|reject)\ from\ ([0-9a-f.:/]+)\ to\ any\ port\ ([0-9:,]+)(\ proto\ (tcp|udp))?$ ]]; then
        scope=${BASH_REMATCH[2]} port=${BASH_REMATCH[3]} proto=${BASH_REMATCH[5]:-both}
        for net in "${LAN[@]}"; do
            if [[ $scope == "$net" ]]; then scope=lan; fi
        done
    fi
}

# Whether an open rule covers PORT/PROTO.
is_open() {
    local rule action port proto scope
    while IFS= read -r rule; do
        parse_rule "$rule"
        if [[ $action == @(allow|limit) && $port == "${1%/*}" && ($proto == "${1#*/}" || $proto == both) ]]; then return 0; fi
    done <<< "$2"
    return 1
}

show() {
    local other rules rule action port proto scope entry name ports each on
    command -v ufw >/dev/null || { printf 'state\tmissing\n'; return; }
    other=$(other_firewall)
    if [[ -n $other ]]; then printf 'state\tother\t%s\n' "$other"; return; fi
    if grep -qs '^ENABLED=yes' /etc/ufw/ufw.conf; then printf 'state\ton\n'; else printf 'state\toff\n'; fi
    rules=$(added)
    while IFS= read -r rule; do
        [[ -n $rule ]] || continue
        parse_rule "$rule"
        printf 'rule\t%s\t%s\t%s\t%s\t%s\n' "$rule" "$port" "$proto" "$scope" "$action"
    done <<< "$rules"
    for entry in "${SERVICES[@]}"; do
        IFS='|' read -r name scope ports <<< "$entry"
        on=on
        for each in $ports; do is_open "$each" "$rules" || on=off; done
        printf 'service\t%s\t%s\t%s\n' "$name" "$on" "$scope"
    done
}

# $1 port or range, $2 tcp or udp, $3 any or lan
allow() {
    local net
    if [[ $3 == lan ]]; then
        for net in "${LAN[@]}"; do ufw allow from "$net" to any port "$1" proto "$2" >&2; done
    else
        ufw allow "$1/$2" >&2
    fi
}

delete_rules() {
    local rule words
    for rule in "$@"; do
        read -ra words <<< "$rule"
        ufw delete "${words[@]}" >&2
    done
}

check_port() {
    local low high
    [[ $1 =~ ^([0-9]{1,5})(:([0-9]{1,5}))?$ ]] || die "Not a port or range: $1"
    low=$((10#${BASH_REMATCH[1]})) high=$((10#${BASH_REMATCH[3]:-${BASH_REMATCH[1]}}))
    ((low >= 1 && high <= 65535 && low <= high)) || die "Ports are 1 to 65535: $1"
}

switch_service() {
    local wanted=$1 state=$2 entry name scope ports each rule action port proto found=()
    for entry in "${SERVICES[@]}"; do
        IFS='|' read -r name scope ports <<< "$entry"
        [[ $name == "$wanted" ]] || continue
        if [[ $state == on ]]; then
            for each in $ports; do allow "${each%/*}" "${each#*/}" "$scope"; done
        else
            while IFS= read -r rule; do
                parse_rule "$rule"
                for each in $ports; do
                    if [[ $action == @(allow|limit) && $port == "${each%/*}" && ($proto == "${each#*/}" || $proto == both) ]]; then
                        found+=("$rule")
                        break
                    fi
                done
            done <<< "$(added)"
            delete_rules "${found[@]}"
        fi
        # An open port is no use without the server behind it.
        if [[ $name == ssh ]] && systemctl cat sshd.service >/dev/null 2>&1; then
            if [[ $state == on ]]; then systemctl enable --now sshd.service >&2
            else systemctl disable --now sshd.service >&2; fi
        fi
        return
    done
    die "No such service: $wanted"
}

usage="Usage: arch-firewall [show] | on | off | open PORT tcp|udp|both [lan] | close RULE... | service NAME on|off"
request=${1:-show}
[[ $# -eq 0 ]] || shift
if [[ $request != show ]]; then
    command -v ufw >/dev/null || die "ufw is not installed."
    other=$(other_firewall)
    [[ -z $other ]] || die "$other is running, so ufw is left alone."
fi
case $request in
    show) ;;
    on) ufw --force enable >&2; systemctl enable ufw.service >&2 ;;
    off) ufw disable >&2 ;;
    open)
        [[ ($# -eq 2 || ($# -eq 3 && $3 == lan)) && $2 =~ ^(tcp|udp|both)$ ]] || die "$usage"
        check_port "$1"
        if [[ $2 == both ]]; then protos=(tcp udp); else protos=("$2"); fi
        for each in "${protos[@]}"; do allow "$1" "$each" "${3:-any}"; done ;;
    close)
        (($#)) || die "$usage"
        rules=$(added)
        # All of them are checked before any is removed.
        for rule in "$@"; do
            grep -qxF -- "$rule" <<< "$rules" || die "No such rule: $rule"
            [[ $rule != *\'* ]] || die "Remove this one in a terminal: sudo ufw delete $rule"
        done
        delete_rules "$@" ;;
    service)
        [[ $# -eq 2 && $2 =~ ^(on|off)$ ]] || die "$usage"
        switch_service "$1" "$2" ;;
    *) die "$usage" ;;
esac
show
