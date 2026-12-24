# Optional tar of an old system that is about to be erased, saved before formatting.
# shellcheck shell=bash disable=SC2034

BACKUP_ON=no BACKUP_HOME=no BACKUP_PATH="" BACKUP_DIR=""

# True when a detected Linux system sits on the partition that will be formatted.
old_system_will_be_erased() {
    [[ $MODE == keep ]] || return 1
    ! keeps_system || return 1
    [[ " ${LINUX_DEVS[*]} " == *" $SYSTEM "* ]]
}

mount_old_system() {
    local opts=ro
    if [[ $(probe TYPE "$SYSTEM") == btrfs ]]; then opts=ro,subvolid=5; fi
    mkdir -p "$WORK/oldsys"
    mount -o "$opts" "$SYSTEM" "$WORK/oldsys"
}

free_bytes() { df -B1 --output=avail "$1" | tail -n 1 | tr -d ' '; }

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
    echo "  - After the partition is formatted, this tar is the only copy of the old system."
    echo "    If the drive it is on fails, the old system is lost."
    echo "  - It can take a long time (an hour or more for a large system), after you confirm the plan."
    echo "  - It is read back and checked. If writing or checking fails, the install stops before"
    echo "    anything is formatted."
    echo "  - Only this partition is saved, not other partitions such as a separate /boot."
    echo "  - To restore it, boot a live USB and run restore.sh from the backup folder. It erases"
    echo "    the partition you pick. LVM, RAID and encrypted drives are not supported."
}

retry_or_die() {
    if answered backup_folder || [[ $UNATTENDED == yes ]]; then die "$1"; fi
    echo "$1"
}

# Asks whether to save a tar of the old system, and where.
ask_backup() {
    local used free path src fstype
    old_system_will_be_erased || return 0
    mount_old_system
    used=$(df -B1 --output=used "$WORK/oldsys" | tail -n 1 | tr -d ' ')
    umount "$WORK/oldsys"
    echo
    echo "The old system on $SYSTEM ($(probe TYPE "$SYSTEM")) will be erased."
    show_backup_warnings
    ask_yes_no backup "Save a backup tar of it first?" || return 0
    while true; do
        ask_text backup_folder "Folder to save it in (Enter = your kept /home)" ""
        path=$TEXT
        if [[ -z $path ]]; then
            BACKUP_HOME=yes BACKUP_PATH=""
            free=$(home_free_bytes)
            break
        fi
        if ! [[ -d $path && -w $path ]]; then retry_or_die "That is not a writable folder."; continue; fi
        src=$(findmnt -no SOURCE --target "$path")
        fstype=$(findmnt -no FSTYPE --target "$path")
        if [[ ${src%%\[*} == "$SYSTEM" || ${src%%\[*} == "$ESP" ]]; then
            retry_or_die "That is on a partition that will be formatted."; continue
        fi
        if [[ $fstype == tmpfs || $fstype == overlay || $fstype == ramfs ]]; then
            retry_or_die "That is in memory and is lost at reboot."; continue
        fi
        BACKUP_HOME=no BACKUP_PATH=$(readlink -f "$path")
        free=$(free_bytes "$BACKUP_PATH")
        break
    done
    BACKUP_ON=yes
    echo "Old system uses $(numfmt --to=iec "$used"); free where it will be saved: $(numfmt --to=iec "$free")."
    if ((free < used)); then echo "WARNING: there may not be enough room. The install stops if it runs out."; fi
}

# Writes system.tar.zst, manifest, ESP files and the restore script; checks the tar.
backup_old_system() {
    local base dir esp=$WORK/esp
    [[ $BACKUP_ON == yes ]] || return 0
    if [[ $BACKUP_HOME == yes ]]; then
        mount -o "$(home_options)" "UUID=$HOME_UUID" "$HOMETOP"
        base=$HOMETOP/.arch-installer-backups
    else
        base=$BACKUP_PATH/arch-installer-backups
    fi
    dir=$base/old-system-$(date +%Y%m%d-%H%M%S)
    mkdir -p "$dir"
    mount_old_system
    echo "Saving the old system to $dir ..."
    {
        echo "created=$(date -Is)"
        echo "os=$(os_name_in "$WORK/oldsys")"
        echo "fs_type=$(probe TYPE "$SYSTEM")"
        echo "fs_uuid=$(probe UUID "$SYSTEM")"
        echo "fs_label=$(probe LABEL "$SYSTEM")"
        echo "esp_uuid=$(probe UUID "$ESP")"
    } > "$dir/manifest"
    if ! tar --xattrs --acls --numeric-owner --one-file-system -I 'zstd -T0 -3' \
        -C "$WORK/oldsys" -cf "$dir/system.tar.zst" . \
        || ! tar -I zstd -tf "$dir/system.tar.zst" >/dev/null; then
        umount "$WORK/oldsys"
        rm -rf "$dir"
        die "The backup failed. Nothing was formatted. Run the script again."
    fi
    umount "$WORK/oldsys"
    efibootmgr -v > "$dir/efibootmgr.txt" 2>/dev/null || true
    mkdir -p "$esp"
    if mount -o ro "$ESP" "$esp" 2>/dev/null; then
        tar -C "$esp" -cf "$dir/esp.tar" .
        umount "$esp"
    fi
    install -m 755 "$HERE/lib/restore-tar.sh" "$dir/restore.sh"
    sync
    if [[ $BACKUP_HOME == yes ]]; then umount "$HOMETOP"; fi
    BACKUP_DIR=$dir
    echo "Backup saved and checked."
}
