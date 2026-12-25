# Optional tar of old Linux systems that are about to be erased, saved before anything is changed.
# shellcheck shell=bash disable=SC2034

BACKUP_ON=no BACKUP_HOME=no BACKUP_PATH="" BACKUP_DIRS=() ERASED_DEVS=() BACKUP_FREE=0

# The disk a device is on (the device itself if it is a whole disk).
disk_of() {
    local parent
    parent=$(lsblk -dno PKNAME "$1" 2>/dev/null || true)
    if [[ -n $parent ]]; then echo "/dev/$parent"; else echo "$1"; fi
}

# Sets ERASED_DEVS to the detected Linux systems the install will destroy: in keep mode the one
# on the system partition that is formatted, in scratch mode every one on the erased disks.
find_erased_systems() {
    local dev disk
    ERASED_DEVS=()
    for dev in "${LINUX_DEVS[@]}"; do
        if [[ $MODE == keep ]]; then
            if ! keeps_system && [[ $dev == "$SYSTEM" ]]; then ERASED_DEVS+=("$dev"); fi
        else
            disk=$(disk_of "$dev")
            if [[ $disk == "$DISK" || ( -n $EXTRA_DISK && $disk == "$EXTRA_DISK" ) ]]; then
                ERASED_DEVS+=("$dev")
            fi
        fi
    done
}

# True if device $1 is on something the install erases or formats.
is_erased() {
    local dev=$1 disk
    if [[ " ${ERASED_DEVS[*]} " == *" $dev "* || $dev == "$ESP" ]]; then return 0; fi
    if [[ $MODE == new ]]; then
        disk=$(disk_of "$dev")
        [[ $disk == "$DISK" || ( -n $EXTRA_DISK && $disk == "$EXTRA_DISK" ) ]] && return 0
    fi
    return 1
}

mount_old_system() {
    local opts=ro
    if [[ $(probe TYPE "$1") == btrfs ]]; then opts=ro,subvolid=5; fi
    mkdir -p "$WORK/oldsys"
    mount -o "$opts" "$1" "$WORK/oldsys"
}

free_bytes() { df -B1 --output=avail "$1" | tail -n 1 | tr -d ' '; }

used_bytes() {
    local used
    mount_old_system "$1"
    used=$(df -B1 --output=used "$WORK/oldsys" | tail -n 1 | tr -d ' ')
    umount "$WORK/oldsys"
    echo "$used"
}

home_free_bytes() {
    local free
    mount -o "ro,$(home_options)" "UUID=$HOME_UUID" "$HOMETOP"
    free=$(free_bytes "$HOMETOP")
    umount "$HOMETOP"
    echo "$free"
}

show_backup_warnings() {
    echo "WARNING: read this before you save a backup of the old system."
    echo "  - The tar is written into the folder you choose, and it needs free space there."
    echo "    Its size is not known until it is written (about half of the used space is typical)."
    echo "  - After the disk is erased or formatted, this tar is the only copy of the old system."
    echo "    If the drive it is on fails, the old system is lost."
    echo "  - It can take a long time (an hour or more for a large system), after you confirm the plan."
    echo "  - It is read back and checked. If writing or checking fails, the install stops before"
    echo "    anything is changed."
    echo "  - Only the Linux filesystems found are saved, not other partitions such as a separate /boot."
    echo "  - To restore one, boot a live USB and run restore.sh from its backup folder. It erases"
    echo "    the partition you pick. LVM, RAID and encrypted drives are not supported."
}

retry_or_die() {
    if answered backup_folder || [[ $UNATTENDED == yes ]]; then die "$1"; fi
    echo "$1"
}

# Asks for the folder. Sets BACKUP_HOME or BACKUP_PATH, and BACKUP_FREE (bytes free there).
ask_backup_folder() {
    local path src fstype prompt="Folder to save it in (a drive that is not erased)" default=()
    if [[ $MODE == keep ]]; then
        prompt="Folder to save it in (Enter = your kept /home)"
        default=("")
    fi
    while true; do
        ask_text backup_folder "$prompt" "${default[@]}"
        path=$TEXT
        if [[ -z $path && $MODE == keep ]]; then
            BACKUP_HOME=yes BACKUP_PATH=""
            BACKUP_FREE=$(home_free_bytes)
            return
        fi
        if ! [[ -d $path && -w $path ]]; then retry_or_die "That is not a writable folder."; continue; fi
        src=$(findmnt -no SOURCE --target "$path")
        fstype=$(findmnt -no FSTYPE --target "$path")
        if is_erased "${src%%\[*}"; then
            retry_or_die "That is on a drive that will be erased or formatted."; continue
        fi
        if [[ $fstype == tmpfs || $fstype == overlay || $fstype == ramfs ]]; then
            retry_or_die "That is in memory and is lost at reboot."; continue
        fi
        BACKUP_HOME=no BACKUP_PATH=$(readlink -f "$path")
        BACKUP_FREE=$(free_bytes "$BACKUP_PATH")
        return
    done
}

# Asks whether to save a tar of each old Linux system that will be erased, and where.
ask_backup() {
    local dev used=0
    find_erased_systems
    ((${#ERASED_DEVS[@]})) || return 0
    echo
    echo "These Linux systems will be erased:"
    for dev in "${ERASED_DEVS[@]}"; do
        echo "  $dev: $(os_name "$dev") ($(probe TYPE "$dev"))"
        used=$((used + $(used_bytes "$dev")))
    done
    show_backup_warnings
    ask_yes_no backup "Save a backup tar of them first?" || return 0
    ask_backup_folder
    BACKUP_ON=yes
    echo "They use $(numfmt --to=iec "$used"); free where it will be saved: $(numfmt --to=iec "$BACKUP_FREE")."
    if ((BACKUP_FREE < used)); then echo "WARNING: there may not be enough room. The install stops if it runs out."; fi
}

# The EFI partition to copy: the chosen one, or in scratch mode one on an erased disk.
backup_esp_device() {
    local dev
    if [[ -n $ESP ]]; then echo "$ESP"; return; fi
    while read -r dev; do
        if [[ $(probe PART_ENTRY_TYPE "$dev") == "$ESP_GUID" ]] && is_erased "$dev"; then
            echo "$dev"; return
        fi
    done < <(list_parts)
}

# Writes system.tar.zst, manifest, EFI files and the restore script for one system.
backup_one_system() {
    local dev=$1 base=$2 dir esp=$WORK/esp esp_dev
    dir=$base/old-system-$(date +%Y%m%d-%H%M%S)-${dev##*/}
    esp_dev=$(backup_esp_device)
    mkdir -p "$dir"
    mount_old_system "$dev"
    echo "Saving $dev to $dir ..."
    {
        echo "created=$(date -Is)"
        echo "os=$(os_name_in "$WORK/oldsys")"
        echo "fs_type=$(probe TYPE "$dev")"
        echo "fs_uuid=$(probe UUID "$dev")"
        echo "fs_label=$(probe LABEL "$dev")"
        echo "esp_uuid=${esp_dev:+$(probe UUID "$esp_dev")}"
    } > "$dir/manifest"
    if ! tar --xattrs --acls --numeric-owner --one-file-system -I 'zstd -T0 -3' \
        -C "$WORK/oldsys" -cf "$dir/system.tar.zst" . \
        || ! tar -I zstd -tf "$dir/system.tar.zst" >/dev/null; then
        umount "$WORK/oldsys"
        rm -rf "$dir"
        die "The backup failed. Nothing was changed. Run the script again."
    fi
    umount "$WORK/oldsys"
    efibootmgr -v > "$dir/efibootmgr.txt" 2>/dev/null || true
    mkdir -p "$esp"
    if [[ -n $esp_dev ]] && mount -o ro "$esp_dev" "$esp" 2>/dev/null; then
        tar -C "$esp" -cf "$dir/esp.tar" .
        umount "$esp"
    fi
    install -m 755 "$HERE/lib/restore-tar.sh" "$dir/restore.sh"
    BACKUP_DIRS+=("$dir")
}

# Runs before anything is formatted or partitioned.
backup_old_system() {
    local dev base
    [[ $BACKUP_ON == yes ]] || return 0
    if [[ $BACKUP_HOME == yes ]]; then
        mount -o "$(home_options)" "UUID=$HOME_UUID" "$HOMETOP"
        base=$HOMETOP/.arch-installer-backups
    else
        base=$BACKUP_PATH/arch-installer-backups
    fi
    for dev in "${ERASED_DEVS[@]}"; do backup_one_system "$dev" "$base"; done
    sync
    if [[ $BACKUP_HOME == yes ]]; then umount "$HOMETOP"; fi
    echo "Backup saved and checked."
}
