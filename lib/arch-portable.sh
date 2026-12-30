#!/usr/bin/env bash
# Installed as arch-portable. Makes and repairs portable drives from this installed system.
#   arch-portable [list]                   USB and other disks, and why one cannot be used
#   arch-portable build [--config FILE]    make a portable drive (erases it)
#   arch-portable repair [--config FILE]   new system on a portable drive, keeping /home
#   arch-portable installer                prints the folder of the installer it uses
# The installer is the one of the same release as these tools: a portable drive carries it,
# elsewhere it is downloaded once and checked against the SHA-256 published with the release.
set -euo pipefail

DIR=/usr/local/lib/arch-installer
SHARE=/usr/local/share/arch-installer
CACHE=/var/cache/arch-installer
die() { echo "ERROR: $*" >&2; exit 1; }
usage="Usage: arch-portable [list] | build [--config FILE] | repair [--config FILE] | installer"

request=${1:-list}
[[ $# -eq 0 ]] || shift
case $request in
    list | build | repair | installer) ;;
    *) echo "$usage"; exit 1 ;;
esac
[[ $EUID -eq 0 ]] || exec sudo "$0" "$request" "$@"

# shellcheck source=/dev/null
source "$DIR/defaults.sh"
load_defaults /etc/arch-installer/defaults.conf "$DIR/defaults.conf"
REPO=${ANSWERS[update_repo]:-zombiehausAI/arch-installer}
[[ $REPO =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "update_repo must be owner/name, not: $REPO"

installer() {
    local version base tmp
    version=$(tr -d '[:space:]' < "$DIR/VERSION") || die "No version of the tools found."
    [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-dev-[0-9]+)?$ ]] || die "Unexpected version: $version"
    if [[ -f $SHARE/arch-install.sh && $(tr -d '[:space:]' < "$SHARE/VERSION" 2>/dev/null) == "$version" ]]; then
        echo "$SHARE"
        return
    fi
    if [[ ! -f $CACHE/$version/arch-installer/arch-install.sh ]]; then
        echo "Downloading the installer of release $version..." >&2
        tmp=$(mktemp -d)
        trap 'rm -rf "${tmp:?}"' RETURN
        base=https://github.com/$REPO/releases/download/v$version
        curl -fsSL --max-time 120 -o "$tmp/arch-installer.tar.gz" "$base/arch-installer.tar.gz" \
            || die "Could not download release $version. Update the tools (arch-tools update) and try again."
        curl -fsSL --max-time 30 -o "$tmp/arch-installer.tar.gz.sha256" "$base/arch-installer.tar.gz.sha256" \
            || die "That release publishes no checksum, so it is not used."
        (cd "$tmp" && sha256sum -c arch-installer.tar.gz.sha256 >/dev/null) \
            || die "The download does not match its checksum."
        # Only this release is kept.
        rm -rf "${CACHE:?}"
        install -d -m 755 "$CACHE/$version"
        tar -xzf "$tmp/arch-installer.tar.gz" -C "$CACHE/$version" --no-same-owner
    fi
    [[ -f $CACHE/$version/arch-installer/arch-install.sh ]] || die "The release holds no installer."
    echo "$CACHE/$version/arch-installer"
}

# drive<TAB>device<TAB>size<TAB>model<TAB>serial<TAB>ok or why not<TAB>portable<TAB>has Linux
list() {
    local src=$1
    # Read in a shell of its own: the installer's files set traps and globals.
    bash -c '
        set -euo pipefail
        src=$1
        source "$src/lib/common.sh"; source "$src/lib/live.sh"; source "$src/lib/detect.sh"
        source "$src/lib/disk.sh"; source "$src/lib/restore.sh"
        source "$src/lib/portable-disk.sh"; source "$src/lib/portable-repair.sh"
        find_live_system
        mkdir -p "$HOMETOP"
        while read -r disk; do
            why=$(portable_refusal "$disk") || why=ok
            made=no linux=no
            if [[ $why == ok ]]; then
                if is_portable_drive "$disk"; then made=yes; fi
                ONLY_DISK=$disk
                LINUX_DEVS=()
                find_homes >/dev/null 2>&1
                ONLY_DISK=""
                if ((${#LINUX_DEVS[@]})); then linux=yes; fi
            fi
            printf "drive\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n" "$disk" "$(disk_field SIZE "$disk")" \
                "$(disk_field MODEL "$disk")" "$(disk_field SERIAL "$disk")" "$why" "$made" "$linux"
        done < <(list_disks)
    ' _ "$src"
}

src=$(installer)
case $request in
    installer) echo "$src" ;;
    list) list "$src" ;;
    build) exec bash "$src/arch-install.sh" --portable "$@" ;;
    repair) exec bash "$src/arch-install.sh" --repair "$@" ;;
esac
