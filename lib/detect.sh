# Looks at the disks and finds /home data worth keeping.
# shellcheck shell=bash disable=SC2034

FOUND=()
# Devices of btrfs filesystems that hold an installed system.
SYSTEM_FS=()
# "device|@old-name" for every system set aside by this installer.
RESTORABLE=()
# Devices of every filesystem that holds an installed Linux, whatever its type.
LINUX_DEVS=()
# Filesystems that can hold a kept /home (they keep Unix owners and permissions).
HOME_FS_TYPES=" btrfs ext2 ext3 ext4 xfs f2fs jfs "

# Every disk except zram and the ones the live system runs from (find_live_system). ONLY_DISK
# narrows it to one, so that a search cannot find another disk's data.
list_disks() {
    lsblk -dpno NAME,TYPE | awk -v live=" ${LIVE_DISKS:-} " -v only="${ONLY_DISK:-}" \
        '$2 == "disk" && $1 !~ /zram/ && !index(live, " " $1 " ") && (only == "" || $1 == only) {print $1}'
}

list_parts() {
    local disk
    while read -r disk; do
        lsblk -lpno NAME,TYPE "$disk" | awk '$2 == "part" {print $1}'
    done < <(list_disks)
}

# Ask the device itself (blkid -p), not a cache, what it holds.
probe() { blkid -p -s "$1" -o value "$2" 2>/dev/null || true; }

mounted() { [[ " ${HOST_MOUNTED:-} " == *" $1 "* || -n $(lsblk -nro MOUNTPOINTS "$1" | tr -d '[:space:]') ]]; }

# Names of the folders in $1 that belong to a regular user.
user_dirs() {
    local dir uid
    for dir in "$1"/*/; do
        [[ -d $dir ]] || continue
        uid=$(stat -c %u "$dir")
        if ((uid >= 1000 && uid < 60000)); then basename "$dir"; fi
    done
}

has_os() {
    local file
    for file in "$1"/{,@/,root/,@rootfs/,@/.snapshots/*/snapshot/}{etc,usr/lib}/os-release; do
        if [[ -e $file || -L $file ]]; then return 0; fi
    done
    return 1
}

# Prints the name of the system installed under folder $1.
os_name_in() {
    local file name=""
    for file in "$1"/{,@/,root/,@rootfs/,@/.snapshots/*/snapshot/}{etc,usr/lib}/os-release; do
        [[ -r $file ]] || continue
        # shellcheck disable=SC1090
        name=$(. "$file" && echo "${PRETTY_NAME:-${NAME:-}}")
        [[ -z $name ]] || break
    done
    echo "${name:-an unidentified system}"
}

# Prints the name of the system installed on device $1, read-only.
os_name() {
    local opts=ro name
    if [[ $(probe TYPE "$1") == btrfs ]]; then opts=ro,subvolid=5; fi
    if ! mount -o "$opts" "$1" "$HOMETOP" 2>/dev/null; then echo "an unreadable system"; return 0; fi
    name=$(os_name_in "$HOMETOP")
    umount "$HOMETOP"
    echo "$name"
}

# add_found uuid type subvolume shared folder
add_found() {
    local users
    users=$(user_dirs "$5" | paste -sd, -)
    if [[ -n $users ]]; then FOUND+=("$1|$2|$3|$4|$users"); fi
}

inspect() {
    local uuid=$1 type=$2 dev=$3 shared=no sub opts=ro found=no
    if [[ $type == btrfs ]]; then opts=ro,subvolid=5; fi
    if ! mount -o "$opts" "$dev" "$HOMETOP" 2>/dev/null; then
        echo "Warning: could not read $dev ($type), so it was not checked for home data."
        return 0
    fi
    # "@" or "@old-*" also mean a system lives here, even after a failed install.
    if has_os "$HOMETOP" || [[ -d $HOMETOP/@ ]] || compgen -G "$HOMETOP/@old-*" >/dev/null; then
        shared=yes
        LINUX_DEVS+=("$dev")
        if [[ $type == btrfs ]]; then SYSTEM_FS+=("$dev"); fi
    fi
    if [[ $type == btrfs ]]; then
        for sub in @home home @/home; do
            # A btrfs subvolume's top folder always has inode number 256.
            [[ -d $HOMETOP/$sub && $(stat -c %i "$HOMETOP/$sub") == 256 ]] || continue
            add_found "$uuid" "$type" "$sub" "$shared" "$HOMETOP/$sub"
            found=yes
        done
    fi
    if [[ $found == no && $shared == no ]]; then
        add_found "$uuid" "$type" "" no "$HOMETOP"
    elif [[ $found == no && -n $(user_dirs "$HOMETOP/home" 2>/dev/null) ]]; then
        echo "Note: $dev has /home inside its system filesystem. That cannot be kept: back it up first."
    fi
    if [[ $type == btrfs ]]; then
        for sub in "$HOMETOP"/@old-*/; do
            if [[ -f $sub/.arch-installer-manifest ]]; then RESTORABLE+=("$dev|$(basename "$sub")"); fi
        done
    fi
    umount "$HOMETOP"
}

find_homes() {
    local dev type uuid seen=" "
    echo "Looking for existing home folders..."
    while read -r dev; do
        type=$(probe TYPE "$dev")
        if [[ $type == crypto_LUKS ]]; then
            echo "Warning: $dev is encrypted and was not checked."
            continue
        fi
        [[ $HOME_FS_TYPES == *" $type "* ]] || continue
        uuid=$(probe UUID "$dev")
        [[ $seen == *" $uuid "* ]] && continue
        seen+="$uuid "
        inspect "$uuid" "$type" "$dev"
    done < <(list_disks; list_parts)
}

# Sets HOME_DEVS to every device belonging to the chosen filesystem.
home_devices() {
    local dev
    HOME_DEVS=()
    while read -r dev; do
        if [[ $(probe UUID "$dev") == "$HOME_UUID" ]]; then HOME_DEVS+=("$dev"); fi
    done < <(list_disks; list_parts)
}

# Devices that could be reused as the system, without formatting.
system_candidates() {
    local dev
    for dev in "${SYSTEM_FS[@]}"; do
        if [[ " ${HOME_DEVS[*]} " == *" $dev "* ]] || mounted "$dev"; then continue; fi
        echo "$dev"
    done
}

# Asks what to do with a home that is being kept. Sets MODE and KEEP_LAYOUT.
ask_layout() {
    local options=()
    if [[ $SHARED == yes || -n $(system_candidates) ]]; then
        options+=("Keep the current layout: nothing is formatted, the old system is moved aside")
    fi
    options+=("Reformat everything except /home" "Start from scratch: ERASES a disk, home is NOT kept")
    choose layout "What should happen" "${options[@]}"
    case $CHOICE in
        Keep*) MODE=keep KEEP_LAYOUT=yes ;;
        Reformat*) MODE=keep KEEP_LAYOUT=no ;;
        *) MODE=new ;;
    esac
}

# A Linux system was found but no home is kept: say what is there and ask what to do.
# Keeping the layout makes a new @home on the old system's filesystem.
ask_system_layout() {
    local dev options=() systems=()
    echo
    echo "Existing Linux systems found:"
    for dev in "${LINUX_DEVS[@]}"; do
        echo "  $dev: $(os_name "$dev") ($(probe TYPE "$dev"))"
    done
    mapfile -t systems < <(system_candidates)
    if ((${#systems[@]})); then
        options+=("Keep the current layout: nothing is formatted, the old system (and any /home in it) is moved aside")
    fi
    options+=("Start from scratch: ERASES a disk")
    choose layout "What should happen" "${options[@]}"
    [[ $CHOICE == Keep* ]] || return 0
    for dev in "${!systems[@]}"; do systems[dev]=$(describe "${systems[dev]}"); done
    choose system "Which system to set aside" "${systems[@]}"
    dev=${CHOICE%% *}
    MODE=keep KEEP_LAYOUT=yes HOME_NEW=yes SHARED=yes HOME_TYPE=btrfs HOME_SUB=@home
    HOME_UUID=$(probe UUID "$dev")
    home_devices
}

offer_homes() {
    local entry users keep_default=""
    # An answer for the layout settles "keep it?": "start" means no, anything else yes.
    if answered layout; then
        if [[ ${ANSWERS[layout],,} == start* ]]; then keep_default=no; else keep_default=yes; fi
    fi
    for entry in "${FOUND[@]}"; do
        IFS='|' read -r HOME_UUID HOME_TYPE HOME_SUB SHARED users <<< "$entry"
        if answered home_uuid && [[ ${ANSWERS[home_uuid]} != "$HOME_UUID" ]]; then continue; fi
        home_devices
        echo
        echo "Found home folders for: $users"
        echo "  on ${HOME_DEVS[*]} ($HOME_TYPE${HOME_SUB:+, subvolume $HOME_SUB})"
        if [[ $SHARED == yes ]]; then echo "  This filesystem also holds the old system."; fi
        if ask_yes_no keep_home "Keep it?" "$keep_default"; then
            ask_layout
            if [[ $MODE == keep ]]; then return; fi
            break
        fi
    done
    MODE=new HOME_UUID="" HOME_TYPE=btrfs HOME_SUB=@home SHARED=no KEEP_LAYOUT=no HOME_NEW=no HOME_DEVS=()
    if ((${#LINUX_DEVS[@]})); then
        ask_system_layout
        if [[ $MODE == keep ]]; then return; fi
    fi
    echo "Starting from scratch: no existing home will be kept."
}
