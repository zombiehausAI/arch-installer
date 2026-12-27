#!/usr/bin/env bash
# Restores an old system saved by arch-installer as a tar. Run it as root from a live USB:
#   bash restore.sh [backup folder]      (the folder defaults to where this script is)
# It ERASES the partition you pick, recreates the old filesystem, and unpacks the tar.
set -euo pipefail

[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
DIR=$(readlink -f "${1:-$(dirname "$(readlink -f "$0")")}")
MNT=$(mktemp -d)
trap 'umount -R "$MNT" 2>/dev/null || true; rmdir "$MNT" 2>/dev/null || true' EXIT

die() { echo "ERROR: $*" >&2; exit 1; }
get() { sed -n "s/^$1=//p" "$DIR/manifest" | head -n 1; }

ask_yes_no() {
    local answer
    while true; do
        read -rp "$1 [y/n]: " answer || die "No answer."
        case $answer in
            [yY] | [yY][eE][sS]) return 0 ;;
            [nN] | [nN][oO]) return 1 ;;
        esac
    done
}

# Installs package $1 with the package manager of this live system.
install_package() {
    local name=$1
    if command -v dnf >/dev/null; then dnf install -y "$name"
    elif command -v apt-get >/dev/null; then apt-get update && apt-get install -y "$name"
    elif command -v pacman >/dev/null; then pacman -Sy --needed --noconfirm "$name"
    elif command -v zypper >/dev/null; then
        if [[ $name == btrfs-progs ]]; then name=btrfsprogs; fi
        zypper --non-interactive install "$name"
    else die "Install $name, then run this again."
    fi
}

# The package that holds mkfs for filesystem type $1.
package_for() {
    case $1 in
        ext2 | ext3 | ext4) echo e2fsprogs ;;
        xfs) echo xfsprogs ;;
        btrfs) echo btrfs-progs ;;
        f2fs) echo f2fs-tools ;;
        jfs) echo jfsutils ;;
        *) die "Unknown filesystem type: $1" ;;
    esac
}

make_filesystem() {
    local type=$1 uuid=$2 label=$3 target=$4
    wipefs -af "$target" >/dev/null
    case $type in
        ext2 | ext3 | ext4) "mkfs.$type" -F -q -U "$uuid" ${label:+-L "$label"} "$target" ;;
        xfs) mkfs.xfs -f -m "uuid=$uuid" ${label:+-L "$label"} "$target" ;;
        btrfs) mkfs.btrfs -f -U "$uuid" ${label:+-L "$label"} "$target" ;;
        f2fs) mkfs.f2fs -f ${label:+-l "$label"} "$target" ;;
        jfs) mkfs.jfs -q ${label:+-L "$label"} "$target" ;;
        *) die "Unknown filesystem type: $type" ;;
    esac
}

# Recreates firmware entries listed in efibootmgr.txt whose files are on the EFI partition.
restore_boot_entries() {
    local esp=$1 mount=$2 line label file part disk name
    local re=$'^Boot[0-9A-Fa-f]{4}\\*? (.*)\t.*File\\(([^)]*)\\)'
    [[ -f $DIR/efibootmgr.txt ]] || return 0
    name=$(basename "$esp")
    part=$(cat "/sys/class/block/$name/partition")
    disk=/dev/$(lsblk -dno PKNAME "$esp")
    while IFS= read -r line; do
        [[ $line =~ $re ]] || continue
        label=${BASH_REMATCH[1]} file=${BASH_REMATCH[2]}
        case $label in Arch | "Windows Boot Manager") continue ;; esac
        [[ -e $mount/${file//\\//} ]] || continue
        if grep -qF " $label" < <(efibootmgr); then continue; fi
        efibootmgr -c -d "$disk" -p "$part" -L "$label" -l "$file" >/dev/null \
            || echo "Warning: could not recreate the boot entry $label."
    done < "$DIR/efibootmgr.txt"
}

main() {
    local type uuid label esp_uuid target typed esp new
    [[ -f $DIR/manifest && -f $DIR/system.tar.zst ]] || die "$DIR is not a backup folder."
    type=$(get fs_type) uuid=$(get fs_uuid) label=$(get fs_label) esp_uuid=$(get esp_uuid)
    command -v "mkfs.$type" >/dev/null || install_package "$(package_for "$type")"
    command -v zstd >/dev/null || install_package zstd
    echo "Backup: $(get os), $type, saved $(get created)"
    echo "WARNING: this ERASES the partition you choose and puts the old system on it."
    lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS
    read -rp "Partition to restore onto (for example /dev/nvme0n1p3): " target
    [[ -b $target ]] || die "$target is not a block device."
    [[ $(findmnt -no SOURCE --target "$DIR" | sed 's/\[.*//') != "$target" ]] \
        || die "The backup is stored on $target."
    read -rp "Type $target again to confirm: " typed
    [[ $typed == "$target" ]] || die "Cancelled."
    swapoff "$target" 2>/dev/null || true
    umount -R "$target" 2>/dev/null || true
    make_filesystem "$type" "$uuid" "$label" "$target"
    udevadm settle
    mount "$target" "$MNT"
    echo "Unpacking (this can take a long time)..."
    tar -I zstd --xattrs --acls --numeric-owner -xpf "$DIR/system.tar.zst" -C "$MNT"
    new=$(blkid -p -s UUID -o value "$target")
    if [[ $new != "$uuid" ]]; then
        sed -i "s/$uuid/$new/g" "$MNT/etc/fstab" 2>/dev/null || true
        echo "WARNING: the filesystem got a new UUID ($new). fstab was updated, but the boot"
        echo "loader may still name the old one. Run its config update from the restored system."
    fi
    umount "$MNT"
    esp=$(blkid -U "$esp_uuid" 2>/dev/null || true)
    if [[ -n $esp && -f $DIR/esp.tar ]]; then
        mount "$esp" "$MNT"
        tar --exclude=./EFI/Microsoft -xf "$DIR/esp.tar" -C "$MNT" --no-same-owner --no-same-permissions
        restore_boot_entries "$esp" "$MNT"
        umount "$MNT"
    else
        echo "The EFI partition was not found or not saved, so boot entries were not restored."
    fi
    echo "Restored $(get os) onto $target. Reboot and remove the USB stick."
    ask_yes_no "Delete this backup folder now?" && rm -rf "$DIR" || true
}

main
