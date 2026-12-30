#!/usr/bin/env bash
# Installed as arch-udev. Your own udev rules: rules for a USB device in one step, adding a
# rules file, and removing one. Arch Control's Devices tab uses it, and so can you.
#   arch-udev [show]                          USB devices and the rules in /etc/udev/rules.d
#   arch-udev add access|nowake|nosleep VID:PID
#       access: your desktop session may use it without root; nowake: it cannot wake the PC;
#       nosleep: it is never suspended to save power
#   arch-udev import NAME.rules BASE64        adds a rules file (a rule can run commands as root)
#   arch-udev remove NAME.rules               a copy is kept in /var/lib/arch-installer
# Rules that belong to packages (/usr/lib/udev) are never touched.
set -euo pipefail

die() { echo "ERROR: $*" >&2; exit 1; }
usage="Usage: arch-udev [show] | add access|nowake|nosleep VID:PID | import NAME.rules BASE64 | remove NAME.rules"
RULES=/etc/udev/rules.d
REMOVED=/var/lib/arch-installer/udev-removed
SYS=/sys/bus/usb/devices

read_one() { if [[ -r $1 ]]; then head -n 1 "$1" | tr -d '\t'; fi; }

show() {
    local dir id name file note
    declare -A seen=()
    for dir in "$SYS"/*; do
        [[ -r $dir/idVendor ]] || continue
        # Hubs are part of the computer, not something plugged in.
        [[ $(read_one "$dir/bDeviceClass") != 09 ]] || continue
        id=$(read_one "$dir/idVendor"):$(read_one "$dir/idProduct")
        [[ -z ${seen[$id]:-} ]] || continue
        seen[$id]=1
        name="$(read_one "$dir/manufacturer") $(read_one "$dir/product")"
        name=${name# }
        printf 'device\t%s\t%s\n' "$id" "${name% }"
    done
    for file in "$RULES"/*.rules; do
        [[ -f $file ]] || continue
        note=$(sed -n '/^# /{s/^# //p;q}' "$file" 2>/dev/null | tr -d '\t') || note=""
        printf 'rule\t%s\t%s\n' "${file##*/}" "$note"
    done
}

check_name() { [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,80}\.rules$ ]] || die "A rules file is named like 70-my-device.rules"; }

reload() {
    udevadm control --reload && udevadm trigger --action=add --subsystem-match=usb --subsystem-match=hidraw --subsystem-match=tty \
        || echo "Saved; it applies after a restart or when the device is plugged in again." >&2
}

add_rule() {
    local kind=$1 id=$2 vendor product match
    [[ $id =~ ^([0-9a-f]{4}):([0-9a-f]{4})$ ]] || die "A device is VID:PID, such as 046d:c52b."
    vendor=${BASH_REMATCH[1]} product=${BASH_REMATCH[2]}
    match="SUBSYSTEM==\"usb\", ATTR{idVendor}==\"$vendor\", ATTR{idProduct}==\"$product\""
    local lines=()
    case $kind in
        access)
            lines=("# Let the logged-in user use USB device $id" "$match, TAG+=\"uaccess\"")
            local sub
            for sub in hidraw tty; do
                lines+=("SUBSYSTEM==\"$sub\", ATTRS{idVendor}==\"$vendor\", ATTRS{idProduct}==\"$product\", TAG+=\"uaccess\"")
            done ;;
        nowake) lines=("# USB device $id cannot wake the computer" "ACTION==\"add\", $match, ATTR{power/wakeup}=\"disabled\"") ;;
        nosleep) lines=("# USB device $id is never suspended" "ACTION==\"add\", $match, ATTR{power/control}=\"on\"") ;;
        *) die "$usage" ;;
    esac
    # Numbered below 73, where uaccess is acted on.
    install -d "$RULES"
    printf '%s\n' "${lines[@]}" > "$RULES/70-arch-$kind-$vendor-$product.rules"
    reload
}

import_rule() {
    local name=$1
    check_name "$name"
    [[ ! -e $RULES/$name ]] || die "$name is there already. Remove it first."
    ((${#2} <= 44000)) || die "That is too large for a rules file."
    tmp=$(mktemp)
    trap 'rm -f "${tmp:-}"' EXIT
    base64 -d <<< "$2" > "$tmp" || die "Could not read the rule."
    udevadm verify "$tmp" >&2 || die "udev cannot read this rule, so it was not added."
    install -D -m 644 "$tmp" "$RULES/$name"
    reload
}

remove_rule() {
    check_name "$1"
    [[ -f $RULES/$1 ]] || die "There is no $RULES/$1."
    install -d "$REMOVED"
    mv "$RULES/$1" "$REMOVED/$1.$(date +%Y%m%d-%H%M%S)"
    reload
}

request=${1:-show}
if [[ $request == show ]]; then
    show
    exit 0
fi
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"
case $request in
    add) (($# == 3)) || die "$usage"; add_rule "$2" "$3" ;;
    import) (($# == 3)) || die "$usage"; import_rule "$2" "$3" ;;
    remove) (($# == 2)) || die "$usage"; remove_rule "$2" ;;
    *) die "$usage" ;;
esac
show
