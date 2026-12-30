# "Repair, keep my stuff": a new system on a portable drive that keeps /home, the hostname, the
# timezone and the saved networks. Nothing is formatted: the old system moves into @old-*.
# shellcheck shell=bash disable=SC2034

# Prints the folder, on the top level mounted at $1, of the newest system there that carries the
# portable marker: the current one, else one set aside (a repair that failed leaves those).
# The current system is btrfs's default subvolume, also after a rollback. The other folders in
# .snapshots are older copies, so they are never searched.
marked_system() {
    local old default
    default=$(btrfs subvolume get-default "$1" | sed -n 's/.* path //p')
    if [[ -n $default ]] && has_marker "$1/$default"; then
        echo "$1/$default"
        return 0
    fi
    while read -r old; do
        default=$(manifest_get "$old" default_path 2>/dev/null || true)
        if [[ -n $default ]] && has_marker "$old/$default"; then
            echo "$old/$default"
            return 0
        fi
    done < <(printf '%s\n' "$1"/@old-* | sort -r)
    return 1
}

has_marker() { [[ -f $1/etc/arch-installer/portable && -s $1/etc/hostname ]]; }

# Whether disk $1 is a drive this installer made: its two partitions and the marker.
is_portable_drive() {
    local parts found=1
    mapfile -t parts < <(lsblk -lnpo NAME,TYPE "$1" | awk '$2 == "part" {print $1}')
    ((${#parts[@]} == 2)) || return 1
    [[ $(probe PART_ENTRY_TYPE "${parts[0]}") == "$ESP_GUID" && $(probe TYPE "${parts[1]}") == btrfs ]] || return 1
    mkdir -p "$HOMETOP"
    mount -o ro,subvolid=5 "${parts[1]}" "$HOMETOP" 2>/dev/null || return 1
    if marked_system "$HOMETOP" >/dev/null; then found=0; fi
    umount "$HOMETOP"
    return "$found"
}

# Reads what is kept from the old system, and picks the user.
load_portable_drive() {
    local old home_line
    mount -o ro,subvolid=5 "$SYSTEM" "$TOP"
    old=$(marked_system "$TOP") || die "The old system on $DISK cannot be read."
    [[ -d $TOP/@home ]] || die "There is no @home on $DISK. Nothing was changed."
    home_line=$(awk '$2 == "/home" {print $1}' "$old/etc/fstab" 2>/dev/null || true)
    [[ -z $home_line || $home_line == "UUID=$HOME_UUID" ]] \
        || die "This drive keeps /home on another filesystem ($home_line). Nothing was changed."
    HOST_NAME=$(head -n 1 "$old/etc/hostname")
    OLD_TZ=$(readlink "$old/etc/localtime" 2>/dev/null | sed 's#.*/zoneinfo/##' || true)
    cp -a "$old/etc/NetworkManager/system-connections" "$WORK/connections" 2>/dev/null || true
    umount "$TOP"
    pick_user
}

confirm_repair() {
    approve "Repair the drive now?" print_repair_plan || die "Cancelled. Nothing was changed."
}

print_repair_plan() {
    echo "================ PLAN ================"
    echo "REPAIR: $(describe_drive "$DISK")"
    echo "KEPT: /home, the user $USER_NAME, hostname $HOST_NAME, timezone $TIMEZONE and saved networks."
    echo "Replaced: the system. Changes you made in /etc are not carried over. Other users are not"
    echo "created again. Nothing is formatted."
    if [[ $REMOVE_OLD == yes ]]; then echo "DELETED afterwards: every older system kept on this drive (@old-*)."
    else echo "The old system stays on the drive in an @old- folder, and takes space."; fi
    echo "Desktop: $DESKTOP    Arch Control app: $INSTALL_UI"
    apps_plan_line
    bundle_plan_line
    portable_warnings
}

# Deletes folder $1 of the top level at $TOP, the subvolumes inside it first.
delete_old() {
    local path
    while read -r path; do
        btrfs subvolume delete "$TOP/$path" >/dev/null
    done < <(btrfs subvolume list "$TOP" | sed -n 's/.* path //p' | awk -v p="$1/" 'index($0, p) == 1' | sort -r)
    if btrfs subvolume show "$TOP/$1" >/dev/null 2>&1; then
        btrfs subvolume delete "$TOP/$1" >/dev/null
    else
        rm -rf "${TOP:?}/$1"
    fi
}

remove_old_systems() {
    local item
    [[ $REMOVE_OLD == yes ]] || return 0
    mount -o subvolid=5 "$SYSTEM" "$TOP"
    for item in "$TOP"/@old-* "$TOP"/@home-before-arch-*; do
        if [[ -e $item ]]; then delete_old "${item##*/}"; echo "Deleted ${item##*/}."; fi
    done
    umount "$TOP"
}

portable_repair() {
    local sep=""
    plan_portable_drive
    [[ $DISK =~ [0-9]$ ]] && sep=p
    ESP=${DISK}${sep}1 SWAP="" SYSTEM=${DISK}${sep}2
    # The keep-layout case of a normal install, with home on the system's own filesystem.
    MODE=keep KEEP_LAYOUT=yes SHARED=yes HOME_NEW=no HOME_TYPE=btrfs HOME_SUB=@home
    HOME_UUID=$(probe UUID "$SYSTEM")
    HOME_DEVS=("$SYSTEM")
    load_portable_drive
    ask_password
    ask_hostname
    ask_timezone
    ask_portable_desktop
    ask_apps
    has_app nvidia || APPS=${APPS:+$APPS,}nvidia
    ask_ui
    ask_home_snapshots
    ask_bundle
    REMOVE_OLD=no
    if ask_yes_no remove_old "Delete older system copies after the repair, to free space?" no; then REMOVE_OLD=yes; fi
    confirm_repair
    check_portable_drive
    build_system
    install_packages
    configure_system
    remove_old_systems
    finish
}
