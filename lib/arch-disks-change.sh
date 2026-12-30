# What arch-disks changes, and the rules that decide which disk may be written to.
# Any doubt is a refusal. Sourced by arch-disks.
# shellcheck shell=bash disable=SC2154

ESP_TYPE=c12a7328-f81f-11d2-ba4b-00a0c93ec93b
STEPS=()

# The devices that fstab and crypttab use, mounted or not.
claimed_devices() {
    local source
    {
        awk '$1 !~ /^#/ && NF > 1 {print $1}' "$FSTAB" 2>/dev/null || true
        awk '$1 !~ /^#/ && NF > 1 {print $2}' "$CRYPTTAB" 2>/dev/null || true
    } | while read -r source; do
        case $source in
            UUID=*|LABEL=*|PARTUUID=*|PARTLABEL=*) findfs "${source//\"/}" 2>/dev/null || true ;;
            /dev/*) readlink -f "$source" ;;
        esac
    done
}

# Prints why $1 must not be written over, and succeeds. Fails, silently, when it may be.
target_refusal() {
    local target=$1 dev parts claimed num type
    type=$(field TYPE "$target")
    if [[ $type != disk && $type != part ]]; then echo "it is not a disk or a partition"; return 0; fi
    if [[ $(field RO "$target") == 1 ]]; then echo "it is read-only"; return 0; fi
    if (($(blockdev --getsize64 "$target") < 1024 ** 3)); then echo "it is smaller than 1 GB"; return 0; fi
    parts=$(lsblk -lnpo NAME "$target") || { echo "it could not be read"; return 0; }
    claimed=$(claimed_devices)
    while read -r dev; do
        type=$(field TYPE "$dev")
        if [[ $type != disk && $type != part ]]; then echo "it is in use by encryption, LVM or RAID"; return 0; fi
        if [[ -n $(lsblk -dno MOUNTPOINTS "$dev" | tr -d '[:space:]') ]] || grep -q "^$dev " /proc/swaps; then
            echo "$dev is in use"
            return 0
        fi
        if grep -qxF -- "$dev" <<< "$claimed"; then echo "this system is set up to use $dev ($FSTAB)"; return 0; fi
        case $(probe TYPE "$dev") in
            crypto_LUKS|LVM2_member|linux_raid_member|zfs_member) echo "$dev holds encryption, LVM, RAID or ZFS"; return 0 ;;
            btrfs)
                num=$(btrfs inspect-internal dump-super "$dev" 2>/dev/null | awk '$1 == "num_devices" {print $2}')
                if [[ $num != 1 ]]; then echo "$dev is part of a btrfs filesystem on several disks"; return 0; fi
                if findmnt -rn -t btrfs -o UUID | grep -qxF -- "$(probe UUID "$dev")"; then
                    echo "$dev belongs to a mounted filesystem"
                    return 0
                fi ;;
        esac
        if [[ $(lsblk -dno PARTTYPE "$dev") == "$ESP_TYPE" ]]; then echo "it has an EFI system partition, so a system may boot from it"; return 0; fi
    done <<< "$parts"
    return 1
}

# The filesystems and partitions on $1, for a person to recognise it by. Nothing for an empty disk.
contents_of() {
    local dev type label out=()
    while read -r dev; do
        type=$(probe TYPE "$dev")
        label=$(probe LABEL "$dev")
        [[ -n $type ]] || { [[ $(field TYPE "$dev") == part ]] && type="partition" || continue; }
        out+=("$type${label:+ \"$label\"}")
    done < <(lsblk -lnpo NAME "$1")
    ((${#out[@]})) || return 0
    printf '%s, ' "${out[@]}" | sed 's/, $//'
}

# What has to be typed to agree to write on $1: the end of the serial number, and for a
# partition its number.
confirm_code() {
    local dev=$1 serial number=""
    if [[ $(field TYPE "$dev") == part ]]; then
        number=-$(cat "/sys/class/block/$(basename "$(readlink -f "$dev")")/partition")
        dev=/dev/$(field PKNAME "$dev")
    fi
    serial=$(field SERIAL "$dev")
    ((${#serial} >= 4)) || die "$dev reports no serial number, so it cannot be told apart. Use btrfs by hand."
    echo "${serial: -4}$number"
}

identity() { echo "$(confirm_code "$1")|$(blockdev --getsize64 "$1")|$(probe UUID "$1")|$(contents_of "$1")"; }

check_target() {
    local why
    [[ -b $1 ]] || die "$1 is not a disk."
    if why=$(target_refusal "$1"); then die "$1 will not be used: $why."; fi
}

# The mounted filesystem at $1, with all its disks present and nothing else working on it.
check_filesystem() {
    local uuid busy
    uuid=$(fs_uuid "$1")
    [[ -n $uuid ]] || die "$1 is not a mounted btrfs filesystem."
    busy=$(cat "/sys/fs/btrfs/$uuid/exclusive_operation" 2>/dev/null || echo none)
    [[ $busy == none ]] || die "$1 is busy ($busy). Wait for it to finish."
}

all_present() {
    if grep -q ' missing$' <<< "$(devices "$1")"; then die "A disk of $1 is missing. Replace it first: arch-disks replace."; fi
}

device_count() { devices "$1" | wc -l; }

# Disks that can be unplugged are for separate storage only: a system or /home on two disks
# does not start without both.
check_internal() { # device mount
    local disk=$1
    [[ $2 == / || $2 == /home ]] || return 0
    [[ $(field TYPE "$disk") != part ]] || disk=/dev/$(field PKNAME "$disk")
    [[ $(field TRAN "$disk") != usb && $(field RM "$disk") != 1 ]] ||
        die "$1 is a removable or USB disk. $2 must stay on disks inside the computer."
}

step() {
    local line
    printf -v line '%q ' "$@"
    # printf escapes commas, which need none, and the line is shown to people.
    line=${line//\\,/,}
    STEPS+=("${line% }")
}

# $1 what is being done, $2 the disk written on, moved from or changed.
carry_out() {
    local what=$1 target=$2 code typed before script hint="the last 4 characters of its serial number"
    code=$(confirm_code "$target")
    [[ $code != *-* ]] || hint+=", then -${code##*-} (partition ${code##*-})"
    if [[ $DRY_RUN == yes ]]; then
        printf 'plan\twhat\t%s\n' "$what"
        printf 'plan\tdisk\t%s\n' "$target"
        printf 'plan\tcode\t%s\n' "$hint"
        printf 'plan\tstep\t%s\n' "${STEPS[@]}"
        return
    fi
    before=$(identity "$target")
    echo
    echo "$what"
    echo "Disk: $target  $(lsblk -dno SIZE,MODEL "$target")  serial $(field SERIAL "$target")"
    echo "This runs:"
    printf '  %s\n' "${STEPS[@]}"
    if [[ -z $CONFIRM ]]; then
        [[ -t 0 ]] || die "Not confirmed: add --confirm CODE."
        read -rp "To go ahead, type $code (anything else stops): " typed
    else
        typed=$CONFIRM
    fi
    [[ ${typed,,} == "${code,,}" ]] || die "That does not match. Nothing was changed."
    [[ $(identity "$target") == "$before" ]] || die "$target changed while this waited. Nothing was done."
    printf -v script '%s\n' "set -euo pipefail" "${STEPS[@]}"
    # Sleeping in the middle of a replace or a balance stops it.
    if [[ $BACKGROUND == yes ]]; then
        systemctl reset-failed "$TASK.service" 2>/dev/null || true
        systemd-run --quiet --unit "$TASK" --description "$what" \
            systemd-inhibit --what=sleep --why="$what" bash -c "$script"
        echo "Started. It keeps running if this window is closed."
    else
        systemd-inhibit --what=sleep --why="$what" bash -c "$script"
        echo "Done."
    fi
}

# Removes old partition tables and filesystem marks, so nothing of them comes back later.
wipe() {
    local dev
    while read -r dev; do
        if [[ $dev != "$1" ]]; then step wipefs -aq "$dev"; fi
    done < <(lsblk -lnpo NAME "$1")
    step wipefs -aq "$1"
}

add_disk() { # device mount [mirror]
    local dev mount=$2 mirror=${3:-} data what
    dev=$(readlink -f "$1")
    check_filesystem "$mount"
    all_present "$mount"
    check_target "$dev"
    check_internal "$dev" "$mount"
    data=$(profile "$mount" Data)
    if [[ $mirror == mirror ]] && (($(blockdev --getsize64 "$dev") < $(used_bytes "$mount"))); then
        die "$dev is too small to hold a second copy of what is on $mount."
    fi
    [[ $data == raid1 ]] && mirror=mirror
    wipe "$dev"
    step btrfs device add -f "$dev" "$mount"
    if [[ $mirror == mirror ]]; then
        what="Add $dev to $mount and keep two copies of everything"
        step btrfs balance start -dconvert=raid1,soft -mconvert=raid1,soft "$mount"
    else
        what="Add $dev to $mount (more room; if EITHER disk fails, count on losing all of it)"
        step btrfs balance start -mconvert=raid1,soft "$mount"
    fi
    carry_out "$what" "$dev"
}

remove_disk() { # device mount
    local dev mount=$2 data count room
    dev=$(readlink -f "$1")
    check_filesystem "$mount"
    all_present "$mount"
    count=$(device_count "$mount")
    ((count > 1)) || die "$mount is on one disk only; there is nothing to remove it to."
    grep -qxF -- "$dev" <<< "$(devices "$mount" | awk '{print $4}')" || die "$dev is not part of $mount."
    data=$(profile "$mount" Data)
    room=$(devices "$mount" | awk -v dev="$dev" '$4 != dev {sum += $2} END {printf "%.0f", sum * 0.95}')
    (($(used_bytes "$mount") < room)) || die "What is on $mount does not fit on the other disks. Delete something first."
    # Two copies need two disks: with one left, metadata is kept twice on it and files once.
    if ((count == 2)); then
        local convert=(-mconvert=dup)
        [[ $data != raid1 ]] || convert+=(-dconvert=single)
        step btrfs balance start -f "${convert[@]}" "$mount"
    fi
    step btrfs device remove "$dev" "$mount"
    carry_out "Remove $dev from $mount, moving its files to the other disks" "$dev"
}

replace_disk() { # devid device mount
    local devid=$1 dev mount=$3 line size
    dev=$(readlink -f "$2")
    [[ $devid =~ ^[0-9]+$ ]] || die "Not a device number: $devid (arch-disks show prints them)."
    check_filesystem "$mount"
    line=$(devices "$mount" | awk -v id="$devid" '$1 == id')
    [[ -n $line ]] || die "$mount has no disk number $devid."
    read -r _ size _ _ <<< "$line"
    check_target "$dev"
    check_internal "$dev" "$mount"
    (($(blockdev --getsize64 "$dev") >= size)) || die "$dev is smaller than the disk it replaces."
    wipe "$dev"
    step btrfs replace start -B -f "$devid" "$dev" "$mount"
    step btrfs filesystem resize "$devid:max" "$mount"
    carry_out "Replace disk $devid of $mount with $dev" "$dev"
}

set_mirror() { # mount on|off
    local mount=$1 data first
    check_filesystem "$mount"
    all_present "$mount"
    (($(device_count "$mount") > 1)) || die "A mirror needs two disks. Add one first: arch-disks add DEVICE $mount mirror."
    data=$(profile "$mount" Data)
    first=$(devices "$mount" | awk 'NR == 1 {print $4}')
    if [[ $2 == on ]]; then
        [[ $data != raid1 ]] || die "$mount already keeps two copies."
        step btrfs balance start -dconvert=raid1,soft -mconvert=raid1,soft "$mount"
        carry_out "Keep two copies of everything on $mount" "$first"
    else
        [[ $data == raid1 ]] || die "$mount already keeps one copy."
        step btrfs balance start -f -dconvert=single,soft "$mount"
        carry_out "Keep one copy of files on $mount (more room; a failing disk then loses them)" "$first"
    fi
}

check_name() {
    [[ $1 =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || die "A name is small letters, digits, - and _: $1"
    ! findmnt -rn -M "/mnt/$1" >/dev/null || die "/mnt/$1 is already in use."
    ! awk -v at="/mnt/$1" '$1 !~ /^#/ && $2 == at {found = 1} END {exit !found}' "$FSTAB" || die "/mnt/$1 is already in $FSTAB."
    [[ ! -d /mnt/$1 || -z $(ls -A "/mnt/$1") ]] || die "/mnt/$1 has files in it."
}

# fstab gets the line once the disk mounts. A missing storage disk must not stop the boot.
add_to_fstab() { # name uuid-command
    local quoted
    printf -v quoted '%q' "$FSTAB"
    step install -d "/mnt/$1"
    STEPS+=("uuid=\$($2)")
    STEPS+=("printf 'UUID=%s /mnt/$1 btrfs noatime,compress=zstd:1,nofail 0 0\\n' \"\$uuid\" >> $quoted")
    step systemctl daemon-reload
    step mount "/mnt/$1"
}

new_storage() { # device name
    local dev name=$2 quoted
    dev=$(readlink -f "$1")
    check_name "$name"
    check_target "$dev"
    printf -v quoted '%q' "$dev"
    wipe "$dev"
    step mkfs.btrfs -q -f -L "$name" "$dev"
    step udevadm settle
    add_to_fstab "$name" "blkid -p -o value -s UUID $quoted"
    # So that the person who asked can put files on it.
    if [[ -n ${SUDO_USER:-} && $SUDO_USER != root ]]; then step chown "$SUDO_USER:" "/mnt/$name"; fi
    carry_out "ERASE $dev and make it a separate disk at /mnt/$name" "$dev"
}

# The files stay, so a mounted or claimed disk is all there is to refuse.
mount_existing() { # device name
    local dev name=$2 uuid
    dev=$(readlink -f "$1")
    check_name "$name"
    [[ -b $dev && $(probe TYPE "$dev") == btrfs ]] || die "$dev holds no btrfs filesystem."
    uuid=$(probe UUID "$dev")
    ! findmnt -rn -t btrfs -o UUID | grep -qxF -- "$uuid" || die "$dev is already mounted."
    ! claimed_devices | grep -qxF -- "$dev" || die "$dev is already set up in $FSTAB."
    add_to_fstab "$name" "echo $uuid"
    carry_out "Mount $dev at /mnt/$name, now and at every start (its files are kept)" "$dev"
}
