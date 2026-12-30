#!/usr/bin/env bash
# Installed as arch-disks. Manages btrfs disks; partitioning is left to other tools.
#   arch-disks [show]
#   arch-disks scrub MOUNT start|cancel         check every copy of every file
#   arch-disks add DEVICE MOUNT [mirror]        grow a filesystem with another disk
#   arch-disks remove DEVICE MOUNT              take a disk out, moving its files off first
#   arch-disks replace DEVID DEVICE MOUNT       put a new disk in the place of one
#   arch-disks mirror MOUNT on|off              keep two copies of everything, or one
#   arch-disks storage DEVICE NAME              a new, separate btrfs disk at /mnt/NAME
#   arch-disks mount DEVICE NAME                an existing btrfs disk at /mnt/NAME, files kept
# A change shows what it will run and asks for the last 4 characters of the disk's serial number
# (--confirm CODE answers that). --background leaves it running as arch-disks-task.service.
# --dry-run only shows what a change would run.
# shellcheck disable=SC2034
set -euo pipefail

die() { echo "ERROR: $*" >&2; exit 1; }

TASK=arch-disks-task
FSTAB=${ARCH_DISKS_FSTAB:-/etc/fstab}
CRYPTTAB=${ARCH_DISKS_CRYPTTAB:-/etc/crypttab}

field() { lsblk -dno "$1" "$2" 2>/dev/null | sed 's/^ *//; s/ *$//'; }
probe() { blkid -p -o value -s "$1" "$2" 2>/dev/null || true; }

# The btrfs filesystems that are mounted, as "uuid mountpoint", each once. "/" wins, then the
# shortest path, so that a system's subvolumes count as one filesystem. A drive unplugged while
# mounted has no UUID any more and is left out.
mounted_filesystems() {
    findmnt -rn -t btrfs -o UUID,TARGET | awk '
        NF == 2 && (!($1 in best) || length($2) < length(best[$1])) {best[$1] = $2}
        END {for (uuid in best) print uuid, best[uuid]}' | sort -k2
}

fs_uuid() { findmnt -rn -M "$1" -t btrfs -o UUID | tail -n 1; }

# devid, size, used and path of each device; the path is "missing" for one that is not there.
devices() {
    btrfs filesystem show --raw "$1" | awk '
        $1 == "devid" {
            path = $8
            if ($0 ~ /MISSING/ || path == "") path = "missing"
            print $2, $4, $6, path
        }'
}

# $1 mountpoint, $2 Data or Metadata: the profile, as "single", "raid1" or "dup".
profile() {
    btrfs filesystem df "$1" | awk -F'[,:] *' -v kind="$2" '$1 == kind {print tolower($2)}' | head -n 1
}

# Bytes of files and metadata, one copy of each.
used_bytes() { btrfs filesystem df -b "$1" | sed -n 's/.*used=\([0-9]*\).*/\1/p' | awk '{sum += $1} END {print sum + 0}'; }

# Tabs and newlines in a label or model would break a line of "show".
clean() { printf '%s' "$1" | tr '\t\n' '  '; }

show_filesystem() { # uuid mount
    local uuid=$1 mount=$2 usage role=other devid size used path errors serial model scrub missing=no
    case $mount in
        /) role=system ;;
        /home) role=home ;;
        /mnt/*) role=storage ;;
    esac
    usage=$(btrfs filesystem usage -b "$mount" 2>/dev/null) || usage=""
    if grep -qi missing <<< "$(btrfs filesystem show "$mount")"; then missing=yes; fi
    printf 'fs\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$uuid" "$(clean "$(findmnt -rn -M "$mount" -o LABEL | tail -n 1)")" "$mount" "$role" \
        "$(awk '/Device size:/ {print $3; exit}' <<< "$usage")" "$(used_bytes "$mount")" \
        "$(awk '/Free \(estimated\):/ {print $3; exit}' <<< "$usage")" \
        "$(profile "$mount" Data)" "$missing"
    while read -r devid size used path; do
        serial="" model="" errors=0
        if [[ $path != missing ]]; then
            serial=$(field SERIAL "$path") model=$(field MODEL "$path")
            # A partition has its disk's serial number and model.
            if [[ -z $serial ]]; then
                local parent
                parent=/dev/$(field PKNAME "$path")
                serial=$(field SERIAL "$parent") model=$(field MODEL "$parent")
            fi
            errors=$(btrfs device stats "$mount" | awk -v tag="[$path]." 'index($1, tag) == 1 {sum += $2} END {print sum + 0}')
        fi
        printf 'dev\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$uuid" "$devid" "$path" "$size" "$used" \
            "$(clean "$serial")" "$(clean "$model")" "$errors"
    done < <(devices "$mount")
    scrub=$(btrfs scrub status "$mount" 2>/dev/null | awk -F': +' '
        /^Status:/ {state = $2} /^Scrub started:/ {when = $2} /^Error summary:/ {errors = $2}
        END {if (state != "") printf "%s\t%s\t%s", state, when, errors}')
    printf 'scrub\t%s\t%s\n' "$uuid" "${scrub:-never}"
    progress "$uuid" "$mount"
    show_subvolumes "$uuid" "$mount"
}

disk_names() { lsblk -dnpo NAME,TYPE | awk '$2 == "disk" && $1 !~ /\/(zram|fd|sr)/ {print $1}'; }

# Where $1, which holds a $2, is mounted. A btrfs on several disks counts for each of them.
show_mounts() {
    local uuid
    case $2 in
        btrfs)
            uuid=$(probe UUID "$1")
            findmnt -rn -t btrfs -o UUID,TARGET,FSROOT |
                awk -v uuid="$uuid" -v dev="$1" '$1 == uuid {printf "mount\t%s\t%s\t%s\n", dev, $2, substr($3, 2)}' ;;
        swap) if grep -q "^$1 " /proc/swaps; then printf 'mount\t%s\tswap\t\n' "$1"; fi ;;
        *) { findmnt -rn -S "$1" -o TARGET || true; } | awk -v dev="$1" '{printf "mount\t%s\t%s\t\n", dev, $1}' ;;
    esac
}

# Every disk, what is on it and where that is mounted.
show_layout() {
    local disk dev type
    while read -r disk; do
        printf 'drive\t%s\t%s\t%s\t%s\n' "$disk" "$(field SIZE "$disk")" \
            "$(clean "$(field SERIAL "$disk")")" "$(clean "$(field MODEL "$disk")")"
        while read -r dev; do
            type=$(probe TYPE "$dev")
            # A disk with a partition table holds nothing itself.
            [[ $dev != "$disk" || -n $type ]] || continue
            printf 'part\t%s\t%s\t%s\t%s\t%s\n' "$disk" "$dev" "$(field SIZE "$dev")" "$type" "$(clean "$(probe LABEL "$dev")")"
            show_mounts "$dev" "$type"
        done < <(lsblk -lnpo NAME "$disk")
    done < <(disk_names)
}

# The subvolumes of a filesystem and where each is mounted. Snapshots are only counted.
show_subvolumes() { # uuid mount
    local mounted snapshots all
    mounted=$(findmnt -rn -t btrfs -o UUID,TARGET,FSROOT | awk -v uuid="$1" '$1 == uuid {print substr($3, 2) "\t" $2}')
    all=$(btrfs subvolume list "$2" | sed 's/^.* path //; s|^<FS_TREE>/||') || return 0
    snapshots=$(btrfs subvolume list -s "$2" | sed 's/^.* path //; s|^<FS_TREE>/||') || snapshots=""
    awk -F'\t' -v uuid="$1" '
        FILENAME == ARGV[1] {if ($1 in at) at[$1] = at[$1] ", " $2; else at[$1] = $2; next}
        FILENAME == ARGV[2] {snapshot[$0] = 1; next}
        $0 != "" {
            if (($0 in snapshot) && !($0 in at)) count++
            else printf "sub\t%s\t%s\t%s\n", uuid, $0, at[$0]
        }
        END {printf "snapshots\t%s\t%d\n", uuid, count}
    ' <(printf '%s\n' "$mounted") <(printf '%s\n' "$snapshots") <(printf '%s\n' "$all")
}

disk_line() { # device disk-with-the-serial state text
    printf 'disk\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$(field SIZE "$1")" \
        "$(clean "$(field SERIAL "$2")")" "$(clean "$(field MODEL "$2")")" "$3" "$(clean "$4")"
}

offer() { # device disk; a refused partition is not worth a line
    local why contents
    if why=$(target_refusal "$1"); then
        if [[ $1 == "$2" ]]; then disk_line "$1" "$2" refused "$why"; fi
    else
        contents=$(contents_of "$1")
        disk_line "$1" "$2" "$([[ -n $contents ]] && echo used || echo empty)" "$contents"
    fi
}

# The disks, and their unused partitions, with what is on each and whether it can be used.
show_disks() {
    local disk part
    while read -r disk; do
        offer "$disk" "$disk"
        while read -r part; do
            offer "$part" "$disk"
        done < <(lsblk -lnpo NAME,TYPE "$disk" | awk '$2 == "part" {print $1}')
    done < <(disk_names)
}

# How far a balance or replace has got.
progress() { # uuid mount
    local text=""
    case $(cat "/sys/fs/btrfs/$1/exclusive_operation" 2>/dev/null) in
        balance*) text=$(btrfs balance status "$2" | sed -n 2p) || true ;;
        "device replace") text=$(btrfs replace status -1 "$2") || true ;;
        "device remove") text="moving files off a disk" ;;
        *) return 0 ;;
    esac
    printf 'progress\t%s\t%s\n' "$1" "$(clean "$text")"
}

show() {
    local uuid mount state
    while read -r uuid mount; do
        # findmnt writes a space in a path as \x20.
        mount=$(printf '%b' "$mount")
        # One that btrfs cannot read must not take the rest of the list with it.
        btrfs filesystem show "$mount" > /dev/null 2>&1 || continue
        show_filesystem "$uuid" "$mount"
    done < <(mounted_filesystems)
    show_layout
    show_disks
    state=$(systemctl show -p ActiveState --value "$TASK.service" 2>/dev/null || true)
    case $state in
        activating|active) printf 'task\trunning\t%s\n' "$(systemctl show -p Description --value "$TASK.service")" ;;
        failed) printf 'task\tfailed\t%s\n' "$(clean "$(journalctl -u "$TASK.service" -n 1 -o cat --no-pager)")" ;;
    esac
}

scrub() { # mount start|cancel
    [[ -n $(fs_uuid "$1") ]] || die "$1 is not a mounted btrfs filesystem."
    case $2 in
        start) btrfs scrub start "$1" >&2 ;;
        cancel) btrfs scrub cancel "$1" >&2 ;;
        *) die "Scrub takes start or cancel." ;;
    esac
}

usage="Usage: arch-disks [show] | scrub MOUNT start|cancel | add DEVICE MOUNT [mirror] | remove DEVICE MOUNT |
       replace DEVID DEVICE MOUNT | mirror MOUNT on|off | storage DEVICE NAME | mount DEVICE NAME
       (--confirm CODE, --background, --dry-run)"

[[ $EUID -eq 0 || -n ${ARCH_DISKS_TEST:-} ]] || exec sudo "$0" "$@"

CONFIRM="" BACKGROUND=no DRY_RUN=no words=()
while (($#)); do
    case $1 in
        --confirm) CONFIRM=${2:-}; shift; (($#)) && shift ;;
        --background) BACKGROUND=yes; shift ;;
        --dry-run) DRY_RUN=yes; shift ;;
        -h|--help) echo "$usage"; exit 0 ;;
        *) words+=("$1"); shift ;;
    esac
done
set -- "${words[@]}"

changes=$(dirname "$(readlink -f "$0")")/arch-disks-change.sh
[[ -f $changes ]] || changes=/usr/local/lib/arch-installer/arch-disks-change.sh
# shellcheck source=lib/arch-disks-change.sh
source "$changes"

request=${1:-show}
[[ $# -eq 0 ]] || shift
case $request in
    show) (($# == 0)) || die "$usage"; show ;;
    scrub) (($# == 2)) || die "$usage"; scrub "$@" ;;
    add) [[ $# -eq 2 || ($# -eq 3 && $3 == mirror) ]] || die "$usage"; add_disk "$@" ;;
    remove) (($# == 2)) || die "$usage"; remove_disk "$@" ;;
    replace) (($# == 3)) || die "$usage"; replace_disk "$@" ;;
    mirror) [[ $# -eq 2 && $2 =~ ^(on|off)$ ]] || die "$usage"; set_mirror "$@" ;;
    storage) (($# == 2)) || die "$usage"; new_storage "$@" ;;
    mount) (($# == 2)) || die "$usage"; mount_existing "$@" ;;
    *) die "$usage" ;;
esac
