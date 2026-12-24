# Looks at the disks and finds /home data worth keeping.
# shellcheck shell=bash disable=SC2034

FOUND=()

# Every disk except zram and the live USB stick itself.
list_disks() {
    local live
    live=$(findmnt -no SOURCE /run/initramfs/live 2>/dev/null || true)
    if [[ -n $live ]]; then live=/dev/$(lsblk -dno PKNAME "$live" 2>/dev/null || true); fi
    lsblk -dpno NAME,TYPE | awk -v live="$live" '$2 == "disk" && $1 !~ /zram/ && $1 != live {print $1}'
}

list_parts() {
    local disk
    while read -r disk; do
        lsblk -lpno NAME,TYPE "$disk" | awk '$2 == "part" {print $1}'
    done < <(list_disks)
}

# Ask the device itself (blkid -p), not a cache, what it holds.
probe() { blkid -p -s "$1" -o value "$2" 2>/dev/null || true; }

mounted() { [[ -n $(lsblk -nro MOUNTPOINTS "$1" | tr -d '[:space:]') ]]; }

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
    umount "$HOMETOP"
}

find_homes() {
    local dev type uuid seen=" "
    echo "Looking for existing home folders..."
    while read -r dev; do
        type=$(probe TYPE "$dev")
        case $type in
            btrfs | ext4 | ext3 | xfs) ;;
            crypto_LUKS) echo "Warning: $dev is encrypted and was not checked."; continue ;;
            *) continue ;;
        esac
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

offer_homes() {
    local entry users
    for entry in "${FOUND[@]}"; do
        IFS='|' read -r HOME_UUID HOME_TYPE HOME_SUB SHARED users <<< "$entry"
        home_devices
        echo
        echo "Found home folders for: $users"
        echo "  on ${HOME_DEVS[*]} ($HOME_TYPE${HOME_SUB:+, subvolume $HOME_SUB})"
        if [[ $SHARED == yes ]]; then echo "  This filesystem also holds the old system."; fi
        if ask_yes_no "Keep it?"; then MODE=keep; return; fi
    done
    MODE=new HOME_UUID="" HOME_TYPE=btrfs HOME_SUB=@home SHARED=no HOME_DEVS=()
    echo "No existing home will be kept."
}
