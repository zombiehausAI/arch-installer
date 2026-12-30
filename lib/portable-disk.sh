# Which drive may become a portable drive. Any doubt is a refusal.
# shellcheck shell=bash disable=SC2034

PORTABLE_MIN_BYTES=$((64 * 1000 ** 3))
# Serial, size and model of the confirmed drive, to see that it is still the same one.
DRIVE_ID=""

disk_field() { lsblk -dno "$1" "$2" 2>/dev/null | sed 's/^ *//; s/ *$//'; }

disk_identity() { echo "$(disk_field SERIAL "$1")|$(blockdev --getsize64 "$1")|$(disk_field MODEL "$1")"; }

describe_drive() {
    echo "$1  $(disk_field SIZE "$1")  $(disk_field MODEL "$1")  serial $(disk_field SERIAL "$1")"
}

# Prints why disk $1 must not be erased, and succeeds. Fails, silently, when it may be.
portable_refusal() {
    local disk=$1 dev type uuid other parts members here num
    if ! grep -qxF -- "$disk" <<< "$(list_disks)"; then echo "the running system is on it"; return 0; fi
    if [[ $(disk_field TRAN "$disk") != usb ]]; then echo "it is not a USB drive"; return 0; fi
    if (($(blockdev --getsize64 "$disk") < PORTABLE_MIN_BYTES)); then echo "it is smaller than 64 GB"; return 0; fi
    dev=$(disk_field SERIAL "$disk")
    if ((${#dev} < 4)); then echo "it reports no usable serial number"; return 0; fi
    parts=$(lsblk -lnpo NAME "$disk") || { echo "it could not be read"; return 0; }
    while read -r dev; do
        type=$(lsblk -dno TYPE "$dev")
        if [[ $type != disk && $type != part ]]; then echo "it is in use by encryption, LVM or RAID"; return 0; fi
        if mounted "$dev" || grep -q "^$dev " /proc/swaps; then echo "$dev is mounted or in use as swap"; return 0; fi
        if [[ " ${HOST_CLAIMED:-} " == *" $dev "* ]]; then echo "this computer's fstab or swap uses $dev"; return 0; fi
    done <<< "$parts"
    # A filesystem that continues on another drive: a multi-device /home, or a copy of one in use.
    while read -r dev; do
        uuid=$(probe UUID "$dev")
        [[ -n $uuid ]] || continue
        while read -r other; do
            grep -qxF -- "$other" <<< "$parts" && continue
            if [[ $(probe UUID "$other") == "$uuid" ]]; then echo "$dev shares a filesystem with $other"; return 0; fi
        done < <(lsblk -lnpo NAME)
        [[ $(probe TYPE "$dev") == btrfs ]] || continue
        # Members that are not plugged in only show in the superblock's count.
        num=$(btrfs inspect-internal dump-super "$dev" 2>/dev/null | awk '$1 == "num_devices" {print $2}')
        here=0
        while read -r members; do
            [[ $(probe UUID "$members") != "$uuid" ]] || here=$((here + 1))
        done <<< "$parts"
        if [[ -z $num ]] || ((num > here)); then echo "$dev is part of a filesystem on several drives"; return 0; fi
    done <<< "$parts"
    return 1
}

# Sets DISK to the drive to erase, confirmed by its serial number.
plan_portable_drive() {
    local disk why serial typed offers=()
    echo
    echo "Looking for USB drives of at least 64 GB..."
    while read -r disk; do
        if why=$(portable_refusal "$disk"); then
            echo "  not offered: $(describe_drive "$disk"): $why"
        elif [[ $REPAIR == yes ]] && ! is_portable_drive "$disk"; then
            echo "  not offered: $(describe_drive "$disk"): it is not a portable drive made by this installer"
        else
            offers+=("$(describe_drive "$disk")")
        fi
    done < <(list_disks)
    if [[ $REPAIR == yes ]]; then
        ((${#offers[@]})) || die "No portable drive to repair. Plug it in, and unmount it if it was opened."
    fi
    ((${#offers[@]})) || die "No drive can be used. Plug in a USB drive of at least 64 GB that nothing is using."
    choose disk "Portable drive ($([[ $REPAIR == yes ]] && echo "to repair" || echo "will be ERASED"))" "${offers[@]}"
    DISK=${CHOICE%% *}
    echo
    echo "Now on $DISK:"
    lsblk -o NAME,SIZE,FSTYPE,LABEL "$DISK"
    serial=$(disk_field SERIAL "$DISK")
    echo "Serial number: $serial"
    ask_text portable_serial "To confirm, type the last 4 characters of that serial number"
    typed=${TEXT,,}
    [[ ${#typed} -ge 4 && ${serial,,} == *"$typed" ]] || die "That does not match. Nothing was changed."
    DRIVE_ID=$(disk_identity "$DISK")
}

# Run again right before anything is written: names and mounts can change while questions wait.
check_portable_drive() {
    local why
    if why=$(portable_refusal "$DISK"); then die "$DISK must not be erased any more: $why."; fi
    [[ $(disk_identity "$DISK") == "$DRIVE_ID" ]] || die "$DISK is not the drive you confirmed. Run the script again."
}
