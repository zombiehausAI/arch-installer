#!/usr/bin/env bash
# Installed on the new system as arch-remove-old. Deletes what the installer kept:
# the old system (@old-*), the home snapshot taken before the install, and anything a
# restore moved aside. Deleting the old system means it can no longer be restored.
set -euo pipefail

[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
MOUNT=$(mktemp -d)
trap 'umount "$MOUNT" 2>/dev/null || true; rmdir "$MOUNT"' EXIT
PATTERNS=('@old-*' '@home-before-arch-*' '@arch-*' '@restored-*' '@home-after-restore-*')

describe_item() {
    case $1 in
        @old-*) echo "the previous system and its EFI backup (needed to restore it)" ;;
        @home-before-arch-*) echo "snapshot of /home from before the install" ;;
        @arch-*) echo "an Arch system that a restore moved aside" ;;
        @restored-*) echo "leftover files from a restore" ;;
        @home-after-restore-*) echo "/home as it was before a rollback" ;;
    esac
}

# Deletes folder $1 (relative to the top level), nested subvolumes first.
delete_item() {
    local path
    while read -r path; do
        btrfs subvolume delete "$MOUNT/$path" >/dev/null
    done < <(btrfs subvolume list "$MOUNT" | sed -n 's/.* path //p' | awk -v p="$1/" 'index($0, p) == 1' | sort -r)
    if btrfs subvolume show "$MOUNT/$1" >/dev/null 2>&1; then
        btrfs subvolume delete "$MOUNT/$1" >/dev/null
    else
        rm -rf "${MOUNT:?}/$1"
    fi
}

# Looks through one filesystem (found by UUID) and offers its leftovers.
clean_filesystem() {
    local dev=$1 pattern item answer found=()
    mount -o subvolid=5 "$dev" "$MOUNT"
    for pattern in "${PATTERNS[@]}"; do
        for item in "$MOUNT"/$pattern; do
            if [[ -e $item ]]; then found+=("${item##*/}"); fi
        done
    done
    for item in "${found[@]}"; do
        echo
        echo "$item on $dev: $(describe_item "$item")"
        read -rp "Delete it? [y/N]: " answer || answer=n
        case $answer in
            [yY] | [yY][eE][sS]) delete_item "$item"; echo "Deleted $item." ;;
            *) echo "Kept $item." ;;
        esac
    done
    umount "$MOUNT"
    return 0
}

# Old-system tar backups the installer saved in /home.
clean_backups() {
    local dir answer
    for dir in /home/.arch-installer-backups/old-system-*; do
        [[ -d $dir ]] || continue
        echo
        echo "$dir: tar backup of the old system ($(du -sh "$dir" | cut -f1))"
        read -rp "Delete it? [y/N]: " answer || answer=n
        case $answer in
            [yY] | [yY][eE][sS]) rm -rf "$dir"; echo "Deleted $dir." ;;
            *) echo "Kept $dir." ;;
        esac
    done
    return 0
}

main() {
    local uuid seen=" " dev target
    clean_backups
    for target in / /home; do
        uuid=$(findmnt -no UUID "$target" 2>/dev/null || true)
        [[ -n $uuid && $seen != *" $uuid "* ]] || continue
        seen+="$uuid "
        dev=$(blkid -U "$uuid")
        [[ $(blkid -s TYPE -o value "$dev") == btrfs ]] || continue
        clean_filesystem "$dev"
    done
    echo
    echo "Done."
}

main
