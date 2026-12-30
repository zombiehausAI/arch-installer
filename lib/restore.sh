# Saves what is needed to bring back a replaced system, and restores it. btrfs only.
# shellcheck shell=bash disable=SC2034

MANIFEST=.arch-installer-manifest
RESTORE_DEV="" RESTORE_NAME="" ROLLBACK_HOME=no
R_DEFAULT="" R_ESP_UUID="" R_HOME_UUID="" R_HOME_SNAP="" R_HOME_ORIG=""

# Called with the old system's filesystem mounted at $TOP and the old system moved into
# $OLD. Records the default subvolume, boot entries and the EFI partition's files.
save_restore_data() {
    local esp=$WORK/esp
    # A portable drive is started by many PCs, so this one's entries mean nothing to it.
    portable || efibootmgr -v > "$OLD/efibootmgr.txt" 2>/dev/null || true
    {
        echo "created=$(date -Is)"
        echo "default_path=$OLD_DEFAULT"
        echo "esp_uuid=$(probe UUID "$ESP")"
        echo "home_uuid=$HOME_UUID"
        echo "home_snap=$HOME_SNAP"
        echo "home_orig=$HOME_ORIG"
    } > "$OLD/$MANIFEST"
    mkdir -p "$esp"
    if mount -o ro "$ESP" "$esp" 2>/dev/null; then
        mkdir "$OLD/esp"
        cp -r --preserve=timestamps "$esp"/. "$OLD/esp/"
        umount "$esp"
    fi
}

manifest_get() { sed -n "s/^$2=//p" "$1/$MANIFEST" | head -n 1; }

restore_label() {
    local label
    mount -o ro,subvolid=5 "$1" "$HOMETOP" || { echo "unreadable"; return 0; }
    label="$(os_name_in "$HOMETOP/$2"), set aside $(manifest_get "$HOMETOP/$2" created)"
    umount "$HOMETOP"
    echo "$label"
}

# True if the home snapshot taken before the install still exists.
home_snapshot_exists() {
    local dev found=1
    [[ -n $R_HOME_SNAP ]] || return 1
    dev=$(blkid -U "$R_HOME_UUID") || return 1
    mount -o ro,subvolid=5 "$dev" "$HOMETOP" || return 1
    if [[ -d $HOMETOP/$R_HOME_SNAP ]]; then found=0; fi
    umount "$HOMETOP"
    return "$found"
}

# Sets ESP from the saved EFI partition UUID (kept when the partition is reformatted).
find_restore_esp() {
    local dev esps=()
    ESP=$(blkid -U "$R_ESP_UUID" 2>/dev/null || true)
    [[ -z $ESP ]] || return 0
    while read -r dev; do
        if [[ $(probe PART_ENTRY_TYPE "$dev") == "$ESP_GUID" ]]; then esps+=("$(describe "$dev")"); fi
    done < <(list_parts)
    ((${#esps[@]})) || die "No EFI partition found."
    choose efi "EFI partition" "${esps[@]}"
    ESP=${CHOICE%% *}
}

# Recreates the firmware boot entries that the install removed.
restore_boot_entries() {
    local line label file name part disk re=$'^Boot[0-9A-Fa-f]{4}\\*? (.*)\t.*File\\(([^)]*)\\)'
    name=$(basename "$ESP")
    part=$(cat "/sys/class/block/$name/partition")
    disk=/dev/$(lsblk -dno PKNAME "$ESP")
    while IFS= read -r line; do
        [[ $line =~ $re ]] || continue
        label=${BASH_REMATCH[1]} file=${BASH_REMATCH[2]}
        case $label in Arch | "Windows Boot Manager") continue ;; esac
        [[ -e $WORK/esp/${file//\\//} ]] || continue
        if grep -qF " $label" < <(efibootmgr); then continue; fi
        efibootmgr -c -d "$disk" -p "$part" -L "$label" -l "$file" >/dev/null \
            || echo "Warning: could not recreate the boot entry $label."
    done < "$1/efibootmgr.txt"
}

plan_restore() {
    mount -o ro,subvolid=5 "$RESTORE_DEV" "$TOP"
    R_DEFAULT=$(manifest_get "$TOP/$RESTORE_NAME" default_path)
    R_ESP_UUID=$(manifest_get "$TOP/$RESTORE_NAME" esp_uuid)
    R_HOME_UUID=$(manifest_get "$TOP/$RESTORE_NAME" home_uuid)
    R_HOME_SNAP=$(manifest_get "$TOP/$RESTORE_NAME" home_snap)
    R_HOME_ORIG=$(manifest_get "$TOP/$RESTORE_NAME" home_orig)
    umount "$TOP"
    find_restore_esp
    ROLLBACK_HOME=no
    if home_snapshot_exists; then
        echo
        echo "A snapshot of /home from just before Arch was installed exists ($R_HOME_SNAP)."
        if ask_yes_no rollback_home "Also roll /home back to it? (the current home is kept as @home-after-restore-*)" no; then
            ROLLBACK_HOME=yes
        fi
    fi
    approve "Restore now?" print_restore_plan || die "Cancelled. Nothing was changed."
}

print_restore_plan() {
    echo "================ RESTORE ================"
    echo "Arch is moved into an @arch- folder on $RESTORE_DEV. Nothing is deleted."
    echo "Brought back: $RESTORE_NAME on $RESTORE_DEV, and its EFI files on $ESP."
    echo "Home rolled back: $ROLLBACK_HOME"
}

rollback_home() {
    local top=$TOP
    if [[ $R_HOME_UUID != "$(probe UUID "$RESTORE_DEV")" ]]; then
        mount -o subvolid=5 "$(blkid -U "$R_HOME_UUID")" "$HOMETOP"
        top=$HOMETOP
    fi
    mv "$top/@home" "$top/@home-after-restore-$1"
    btrfs subvolume snapshot "$top/$R_HOME_SNAP" "$top/@home"
    if [[ $top == "$HOMETOP" ]]; then umount "$HOMETOP"; fi
}

restore_system() {
    local stamp arch old item name
    stamp=$(date +%Y%m%d-%H%M%S)
    mount -o subvolid=5 "$RESTORE_DEV" "$TOP"
    old=$TOP/$RESTORE_NAME
    arch=$(mktemp -d "$TOP/@arch-$stamp-XXXX")
    chmod 755 "$arch"
    for item in "$TOP"/* "$TOP"/.[!.]*; do
        name=${item##*/}
        [[ -e $item || -L $item ]] || continue
        case $name in @home | @home-* | @old-* | @arch-*) continue ;; esac
        mv "$item" "$arch/"
    done
    for item in "$old"/* "$old"/.[!.]*; do
        name=${item##*/}
        [[ -e $item || -L $item ]] || continue
        case $name in "$MANIFEST" | efibootmgr.txt | esp) continue ;; esac
        [[ ! -e $TOP/$name ]] || die "$name already exists in the top level."
        mv "$item" "$TOP/"
    done
    if [[ $ROLLBACK_HOME == yes ]]; then rollback_home "$stamp"; fi
    if [[ -n $R_HOME_ORIG && -e $TOP/@home ]]; then mv "$TOP/@home" "$TOP/$R_HOME_ORIG"; fi
    if [[ -n $R_DEFAULT ]]; then
        btrfs subvolume set-default "$TOP/$R_DEFAULT"
    else
        btrfs subvolume set-default 5 "$TOP"
    fi
    mkdir -p "$WORK/esp"
    mount "$ESP" "$WORK/esp"
    if [[ -d $old/esp ]]; then
        tar -C "$old/esp" --exclude=./EFI/Microsoft -cf - . | tar -C "$WORK/esp" -xf - --no-same-owner --no-same-permissions
    fi
    restore_boot_entries "$old"
    umount "$WORK/esp"
    mv "$old" "$TOP/@restored-${RESTORE_NAME#@old-}"
    umount "$TOP"
}

# Offers to restore. Returns 0 if a system was restored, 1 if not wanted or none found.
offer_restore() {
    local entry dev name items=()
    ((${#RESTORABLE[@]})) || return 1
    echo
    echo "Systems set aside by an earlier run of this installer:"
    for entry in "${RESTORABLE[@]}"; do
        IFS='|' read -r dev name <<< "$entry"
        items+=("$dev $name $(restore_label "$dev" "$name")")
    done
    printf '  %s\n' "${items[@]}"
    ask_yes_no restore "Restore one of them instead of installing?" no || return 1
    choose restore_which "Which one" "${items[@]}"
    RESTORE_DEV=${CHOICE%% *}
    name=${CHOICE#* }
    RESTORE_NAME=${name%% *}
    plan_restore
    restore_system
    echo "Restored. Reboot, and remove the USB stick."
}
