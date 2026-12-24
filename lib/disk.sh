# Chooses, partitions, formats and mounts the disks.
# shellcheck shell=bash disable=SC2034

ESP_GUID=c12a7328-f81f-11d2-ba4b-00a0c93ec93b
SUBVOLS=(var usr/local srv root opt .snapshots)

describe() {
    echo "$1  $(lsblk -dno SIZE "$1")  $(probe TYPE "$1")  $(probe LABEL "$1")"
}

plan_new() {
    local disks=() others=() disk
    while read -r disk; do
        mounted "$disk" || disks+=("$(describe "$disk")")
    done < <(list_disks)
    lsblk -o NAME,SIZE,MODEL,FSTYPE,LABEL
    choose "Disk to install on (will be ERASED)" "${disks[@]}"
    DISK=${CHOICE%% *}
    (($(blockdev --getsize64 "$DISK") > 40 * 1000 ** 3)) || die "The disk must be larger than 40 GB."
    for disk in "${disks[@]}"; do
        [[ ${disk%% *} == "$DISK" ]] || others+=("$disk")
    done
    if ((${#others[@]})); then
        choose "Second disk to add to /home (will be ERASED)" none "${others[@]}"
        if [[ $CHOICE != none ]]; then EXTRA_DISK=${CHOICE%% *}; fi
    fi
}

# Picks the EFI, swap and system partitions around the home that is being kept.
plan_keep() {
    local esps=() swaps=() systems=() dev
    while read -r dev; do
        mounted "$dev" && [[ $(probe TYPE "$dev") != swap ]] && continue
        if [[ $(probe PART_ENTRY_TYPE "$dev") == "$ESP_GUID" ]]; then
            esps+=("$(describe "$dev")")
        elif [[ $(probe TYPE "$dev") == swap ]]; then
            swaps+=("$(describe "$dev")")
        elif [[ " ${HOME_DEVS[*]} " != *" $dev "* ]] && (($(blockdev --getsize64 "$dev") > 20 * 1000 ** 3)); then
            systems+=("$(describe "$dev")")
        fi
    done < <(list_parts)

    ((${#esps[@]})) || die "No EFI partition found."
    choose "EFI partition" "${esps[@]}"
    ESP=${CHOICE%% *}
    if ((${#swaps[@]})); then
        choose "Swap partition" "${swaps[@]}"
        SWAP=${CHOICE%% *}
    fi
    if [[ $SHARED == yes ]]; then
        SYSTEM=${HOME_DEVS[0]}
    else
        ((${#systems[@]})) || die "No partition over 20 GB is free for the system."
        choose "Partition for the system (will be FORMATTED)" "${systems[@]}"
        SYSTEM=${CHOICE%% *}
    fi
}

pick_user() {
    local found=() dir opts=ro
    if [[ $HOME_TYPE == btrfs ]]; then opts=ro,subvolid=5; fi
    mount -o "$opts" "UUID=$HOME_UUID" "$HOMETOP"
    mapfile -t found < <(user_dirs "$HOMETOP/$HOME_SUB")
    choose "Which home folder is yours" "${found[@]}"
    USER_NAME=$CHOICE
    USER_ID=$(stat -c %u "$HOMETOP/$HOME_SUB/$USER_NAME")
    GROUP_ID=$(stat -c %g "$HOMETOP/$HOME_SUB/$USER_NAME")
    echo "User: $USER_NAME"
    umount "$HOMETOP"
}

confirm_plan() {
    echo
    echo "================ PLAN ================"
    if [[ $MODE == new ]]; then
        echo "ERASED completely: $DISK $EXTRA_DISK"
    else
        echo "KEPT: your home on ${HOME_DEVS[*]}"
        echo "FORMATTED: $ESP (EFI, unless Windows uses it) ${SWAP:+$SWAP (swap)}"
        if [[ $SHARED == yes ]]; then
            echo "NOT formatted: $SYSTEM. The old system is moved into an @old- folder on it."
        else
            echo "FORMATTED: $SYSTEM (system, $(lsblk -dno SIZE "$SYSTEM"))"
        fi
    fi
    echo "User: $USER_NAME    Hostname: $HOST_NAME"
    ask_yes_no "Install now?" || die "Cancelled. Nothing was changed."
}

# Large disks get the openSUSE-style layout; small ones keep home beside the system.
partition_new() {
    local disk sep="" big=no
    if (($(blockdev --getsize64 "$DISK") > 400 * 1000 ** 3)); then big=yes; fi
    for disk in "$DISK" $EXTRA_DISK; do
        swapoff "$disk"* 2>/dev/null || true
        wipefs -af "$disk"
        sgdisk --zap-all "$disk"
    done
    [[ $DISK =~ [0-9]$ ]] && sep=p
    ESP=${DISK}${sep}1 SWAP=${DISK}${sep}2 SYSTEM=${DISK}${sep}3
    if [[ $big == yes ]]; then
        sgdisk -n1:0:+488M -t1:ef00 -n2:0:+61035M -t2:8200 \
            -n3:0:+244140M -t3:8300 -n4:0:0 -t4:8300 "$DISK"
    else
        sgdisk -n1:0:+1G -t1:ef00 -n2:0:+8G -t2:8200 -n3:0:0 -t3:8300 "$DISK"
    fi
    partprobe "$DISK"
    udevadm settle
    if [[ $big == yes ]]; then
        HOMEPART=${DISK}${sep}4
        wipefs -af "$HOMEPART"
        mkfs.btrfs -f "$HOMEPART" ${EXTRA_DISK:+"$EXTRA_DISK"}
    else
        SHARED=yes HOMEPART=$SYSTEM
        mkfs.btrfs -f "$SYSTEM" ${EXTRA_DISK:+"$EXTRA_DISK"}
    fi
    HOME_UUID=$(probe UUID "$HOMEPART")
    mount -o subvolid=5 "UUID=$HOME_UUID" "$HOMETOP"
    btrfs subvolume create "$HOMETOP/@home"
    umount "$HOMETOP"
}

windows_on_esp() {
    local found=1
    mount -o ro "$ESP" "$HOMETOP" 2>/dev/null || return 1
    if [[ -d $HOMETOP/EFI/Microsoft ]]; then found=0; fi
    umount "$HOMETOP"
    return "$found"
}

# Keeps a filesystem that holds both: home goes to @home, everything else to @old-*.
set_aside_old_system() {
    local old item name
    # mktemp gives a new folder even if a run a moment ago made one.
    old=$(mktemp -d "$TOP/@old-$(date +%Y%m%d-%H%M%S)-XXXX")
    chmod 755 "$old"
    if [[ $HOME_SUB != @home ]]; then
        [[ ! -e $TOP/@home ]] || die "Both @home and $HOME_SUB exist. Sort that out first."
        mv "$TOP/$HOME_SUB" "$TOP/@home"
        HOME_SUB=@home
    fi
    for item in "$TOP"/* "$TOP"/.[!.]*; do
        name=${item##*/}
        [[ -e $item || -L $item ]] || continue
        case $name in @home | @old-* | @home-before-*) continue ;; esac
        mv "$item" "$old/"
    done
}

make_subvolumes() {
    local sub
    mount -o subvolid=5 "$SYSTEM" "$TOP"
    if [[ $MODE == keep && $SHARED == yes ]]; then set_aside_old_system; fi
    btrfs subvolume create "$TOP/@"
    mkdir -p "$TOP/@/usr"
    for sub in "${SUBVOLS[@]}"; do
        btrfs subvolume create "$TOP/@/$sub"
    done
    chattr +C "$TOP/@/var"
    mkdir "$TOP/@/.snapshots/1"
    btrfs subvolume create "$TOP/@/.snapshots/1/snapshot"
    btrfs subvolume set-default "$TOP/@/.snapshots/1/snapshot"
    umount "$TOP"
}

home_options() {
    local opts=noatime
    if [[ $HOME_TYPE == btrfs ]]; then
        opts+=",compress=zstd:1${HOME_SUB:+,subvol=$HOME_SUB}"
        if [[ -z $HOME_SUB ]]; then opts+=",subvolid=5"; fi
    fi
    echo "$opts"
}

build_system() {
    local sub
    if windows_on_esp; then
        echo "Windows boot files found: $ESP is not formatted."
    else
        mkfs.fat -F32 "$ESP"
    fi
    if [[ -n $SWAP ]]; then
        swapoff "$SWAP" 2>/dev/null || true
        mkswap -f "$SWAP"
    fi
    if [[ $SHARED == no ]]; then mkfs.btrfs -f "$SYSTEM"; fi
    udevadm settle
    make_subvolumes

    mount "$SYSTEM" "$TARGET"
    for sub in "${SUBVOLS[@]}"; do
        mkdir -p "$TARGET/$sub"
        mount -o "subvol=@/$sub" "$SYSTEM" "$TARGET/$sub"
    done
    mkdir -p "$TARGET/home" "$TARGET/boot/efi"
    mount -o "$(home_options)" "UUID=$HOME_UUID" "$TARGET/home"
    mount -o umask=0077 "$ESP" "$TARGET/boot/efi"
    if [[ $MODE == keep && -n $HOME_SUB ]]; then
        mount -o subvolid=5 "UUID=$HOME_UUID" "$HOMETOP"
        btrfs subvolume snapshot -r "$HOMETOP/$HOME_SUB" "$HOMETOP/@home-before-arch-$(date +%Y%m%d-%H%M%S)"
        umount "$HOMETOP"
    fi
}
