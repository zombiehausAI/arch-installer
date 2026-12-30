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
    choose disk "Disk to install on (will be ERASED)" "${disks[@]}"
    DISK=${CHOICE%% *}
    (($(blockdev --getsize64 "$DISK") > 40 * 1000 ** 3)) || die "The disk must be larger than 40 GB."
    for disk in "${disks[@]}"; do
        [[ ${disk%% *} == "$DISK" ]] || others+=("$disk")
    done
    if ((${#others[@]})); then
        choose extra_disk "Second disk to add to /home (will be ERASED)" none "${others[@]}"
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
    choose efi "EFI partition" "${esps[@]}"
    ESP=${CHOICE%% *}
    if ((${#swaps[@]})); then
        choose swap "Swap partition" "${swaps[@]}"
        SWAP=${CHOICE%% *}
    fi
    if [[ $SHARED == yes ]]; then
        SYSTEM=${HOME_DEVS[0]}
    elif [[ $KEEP_LAYOUT == yes ]]; then
        mapfile -t systems < <(system_candidates)
        for dev in "${!systems[@]}"; do systems[dev]=$(describe "${systems[dev]}"); done
        choose system "Partition holding the old system (kept, not formatted)" "${systems[@]}"
        SYSTEM=${CHOICE%% *}
    else
        ((${#systems[@]})) || die "No partition over 20 GB is free for the system."
        choose system "Partition for the system (will be FORMATTED)" "${systems[@]}"
        SYSTEM=${CHOICE%% *}
    fi
    if [[ $KEEP_LAYOUT == yes && $HOME_NEW == no ]]; then confirm_old_system; fi
}

# Keeping the layout reuses a system filesystem: the old Linux must be confirmed.
confirm_old_system() {
    local name
    name=$(os_name "$SYSTEM")
    echo
    echo "Found $name on $SYSTEM."
    echo "It will stay on disk in an @old- folder, but it will no longer boot."
    ask_yes_no confirm "Install Arch next to your home and set the system on $SYSTEM aside?" \
        || die "Cancelled. Nothing was changed."
}

pick_user() {
    local found=() dir opts=ro
    if [[ $HOME_TYPE == btrfs ]]; then opts=ro,subvolid=5; fi
    mount -o "$opts" "UUID=$HOME_UUID" "$HOMETOP"
    mapfile -t found < <(user_dirs "$HOMETOP/$HOME_SUB")
    choose username "Which home folder is yours" "${found[@]}"
    USER_NAME=$CHOICE
    USER_ID=$(stat -c %u "$HOMETOP/$HOME_SUB/$USER_NAME")
    GROUP_ID=$(stat -c %g "$HOMETOP/$HOME_SUB/$USER_NAME")
    echo "User: $USER_NAME"
    umount "$HOMETOP"
}

confirm_plan() {
    approve "Install now?" print_plan || die "Cancelled. Nothing was changed."
}

print_plan() {
    echo "================ PLAN ================"
    if [[ $MODE == new ]]; then
        echo "ERASED completely: $DISK $EXTRA_DISK"
    else
        if [[ $HOME_NEW == yes ]]; then
            echo "NEW home (@home) on ${HOME_DEVS[*]}. The old /home stays inside the @old- folder."
        else
            echo "KEPT: your home on ${HOME_DEVS[*]}"
        fi
        if [[ $KEEP_LAYOUT == yes ]]; then
            echo "NOT formatted: $ESP (EFI) ${SWAP:+$SWAP (swap)}"
        else
            echo "FORMATTED: $ESP (EFI, unless Windows uses it) ${SWAP:+$SWAP (swap)}"
        fi
        if [[ $SHARED == yes || $KEEP_LAYOUT == yes ]]; then
            echo "NOT formatted: $SYSTEM. The old system is moved into an @old- folder on it."
        else
            echo "FORMATTED: $SYSTEM (system, $(lsblk -dno SIZE "$SYSTEM"))"
        fi
    fi
    if [[ $BACKUP_ON == yes ]]; then
        echo "BACKUP: a tar of ${ERASED_DEVS[*]} is saved in ${BACKUP_PATH:-your kept /home} first."
    fi
    if [[ $MODE == keep ]] && keeps_system; then
        echo "The old system can be brought back later by running this installer again."
    fi
    echo "User: $USER_NAME    Hostname: $HOST_NAME    Timezone: $TIMEZONE"
    echo "Desktop: $DESKTOP    Secure Boot: $SB_PLAN (shim = key enrolled at first boot, skip = off)"
    echo "Snapshots of /home: $HOME_SNAPSHOTS    Arch Control app: $INSTALL_UI"
    apps_plan_line
    bundle_plan_line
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
        wipefs -af "$SYSTEM"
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
    local item name
    OLD_DEFAULT=$(btrfs subvolume get-default "$TOP" | sed -n 's/.* path //p')
    # mktemp gives a new folder even if a run a moment ago made one.
    OLD=$(mktemp -d "$TOP/@old-$(date +%Y%m%d-%H%M%S)-XXXX")
    chmod 755 "$OLD"
    if [[ $SHARED == yes && $HOME_SUB != @home ]]; then
        [[ ! -e $TOP/@home ]] || die "Both @home and $HOME_SUB exist. Sort that out first."
        mv "$TOP/$HOME_SUB" "$TOP/@home"
        HOME_ORIG=$HOME_SUB
        HOME_SUB=@home
    fi
    for item in "$TOP"/* "$TOP"/.[!.]*; do
        name=${item##*/}
        [[ -e $item || -L $item ]] || continue
        case $name in @old-*) continue ;; esac
        if [[ $SHARED == yes ]]; then
            case $name in @home | @home-before-*) continue ;; esac
        fi
        mv "$item" "$OLD/"
    done
}

# True when the system filesystem already exists and must not be formatted.
keeps_system() { [[ $SHARED == yes || $KEEP_LAYOUT == yes ]]; }

# Moves the old system aside and saves what a restore needs, before anything is formatted.
set_aside_system() {
    if [[ $HOME_NEW == no && -n $HOME_SUB ]]; then HOME_SNAP=@home-before-arch-$(date +%Y%m%d-%H%M%S); fi
    mount -o subvolid=5 "$SYSTEM" "$TOP"
    set_aside_old_system
    save_restore_data
    umount "$TOP"
}

make_subvolumes() {
    local sub
    mount -o subvolid=5 "$SYSTEM" "$TOP"
    if [[ $HOME_NEW == yes ]]; then btrfs subvolume create "$TOP/@home"; fi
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
        opts+=",compress=$HOME_COMPRESS${HOME_SUB:+,subvol=$HOME_SUB}"
        if [[ -z $HOME_SUB ]]; then opts+=",subvolid=5"; fi
    fi
    echo "$opts"
}

build_system() {
    local sub esp_id swap_uuid
    if [[ $MODE == keep ]] && keeps_system; then set_aside_system; fi
    # Same IDs as before, so the old system's fstab still finds them after a restore.
    esp_id=$(probe UUID "$ESP")
    if [[ -n $SWAP ]]; then swap_uuid=$(probe UUID "$SWAP"); fi
    if [[ $KEEP_LAYOUT == yes ]]; then
        echo "Keeping $ESP and ${SWAP:-no swap} as they are."
    elif windows_on_esp; then
        echo "Windows boot files found: $ESP is not formatted."
    else
        wipefs -af "$ESP"
        mkfs.fat -F32 ${esp_id:+-i "${esp_id//-/}"} "$ESP"
    fi
    if [[ -n $SWAP && $KEEP_LAYOUT == no ]]; then
        swapoff "$SWAP" 2>/dev/null || true
        wipefs -af "$SWAP"
        mkswap -f ${swap_uuid:+-U "$swap_uuid"} "$SWAP"
    fi
    if ! keeps_system; then
        # TRIM does not always zero a device, so an old ext4 or XFS signature must be removed.
        wipefs -af "$SYSTEM"
        mkfs.btrfs -f "$SYSTEM"
    fi
    udevadm settle
    make_subvolumes

    mount -o "$BTRFS_MOUNT" "$SYSTEM" "$TARGET"
    for sub in "${SUBVOLS[@]}"; do
        mkdir -p "$TARGET/$sub"
        mount -o "$BTRFS_MOUNT,subvol=@/$sub" "$SYSTEM" "$TARGET/$sub"
    done
    mkdir -p "$TARGET/home" "$TARGET/boot/efi"
    mount -o "$(home_options)" "UUID=$HOME_UUID" "$TARGET/home"
    mount -o umask=0077 "$ESP" "$TARGET/boot/efi"
    if [[ -n $HOME_SNAP ]]; then
        mount -o subvolid=5 "UUID=$HOME_UUID" "$HOMETOP"
        btrfs subvolume snapshot -r "$HOMETOP/$HOME_SUB" "$HOMETOP/$HOME_SNAP"
        umount "$HOMETOP"
    fi
}
