#!/usr/bin/env bash
# Installed as arch-channel. Chooses which releases the helper commands and Arch Control come
# from: stable (the latest release) or development (the newest pre-release of the development
# branch, for testing). It is a command of its own so that it survives a switch to a release
# that does not have it.
#   arch-channel                           prints the channel
#   arch-channel stable|development        switches to it and installs its newest tools
#   arch-channel tag stable|development    prints its newest release tag (arch-tools uses this)
set -euo pipefail

DIR=/usr/local/lib/arch-installer
CHANNEL_FILE=/etc/arch-installer/channel
# What install-tools.sh put on this system, to take out what another release does not have.
INSTALLED=$DIR/installed-files
usage="Usage: arch-channel [stable|development]"
die() { echo "ERROR: $*" >&2; exit 1; }
# shellcheck source=/dev/null
source "$DIR/defaults.sh"
load_defaults /etc/arch-installer/defaults.conf "$DIR/defaults.conf"
REPO=${ANSWERS[update_repo]:-zombiehausAI/arch-installer}
[[ $REPO =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "update_repo must be owner/name, not: $REPO"

# GitHub's "latest release" never includes pre-releases, so stable users never see them.
newest_tag() {
    local api=https://api.github.com/repos/$REPO/releases tags
    case $1 in
        stable)
            tags=$(curl -fsSL --max-time 15 "$api/latest") || return 1
            sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' <<< "$tags" | head -n 1 ;;
        development)
            tags=$(curl -fsSL --max-time 15 "$api?per_page=30") || return 1
            sed -n 's/.*"tag_name": *"\(v[0-9.]*-dev-[0-9]*\)".*/\1/p' <<< "$tags" | sort -V | tail -n 1 ;;
        *) die "$usage" ;;
    esac
}

# Removes what the release left behind had and the one just installed does not. $1 is the old
# list, $2 the output of the install.
remove_leftovers() {
    local path
    while IFS= read -r path; do
        [[ $path == /usr/local/@(bin|sbin|lib)/* && $path != *..* && $path != /usr/local/bin/arch-channel ]] || continue
        if ! grep -qxF "  installed $path" "$2" && [[ -e $path ]]; then
            sudo rm -f -- "$path"
            echo "  removed $path"
        fi
    done < "$1"
}

switch_to() {
    local channel=$1 tag base
    tag=$(newest_tag "$channel") || die "Could not reach GitHub."
    [[ -n $tag ]] || die "No $channel release has been published yet."
    echo "Switching to $channel: $tag"
    tmp=$(mktemp -d)
    trap 'rm -rf "${tmp:?}"' EXIT
    base=https://github.com/$REPO/releases/download/$tag
    curl -fsSL --max-time 120 -o "$tmp/arch-installer.tar.gz" "$base/arch-installer.tar.gz" \
        || die "Could not download $tag. Nothing was changed."
    curl -fsSL --max-time 30 -o "$tmp/arch-installer.tar.gz.sha256" "$base/arch-installer.tar.gz.sha256" \
        || die "$tag publishes no checksum, so it is not installed."
    (cd "$tmp" && sha256sum -c arch-installer.tar.gz.sha256 >/dev/null) \
        || die "The download does not match its checksum. Nothing was installed."
    cp "$INSTALLED" "$tmp/before" 2>/dev/null || : > "$tmp/before"
    arch-tools update --file "$tmp/arch-installer.tar.gz" | tee "$tmp/output"
    remove_leftovers "$tmp/before" "$tmp/output"
    sudo install -d "${CHANNEL_FILE%/*}"
    echo "$channel" | sudo tee "$CHANNEL_FILE" >/dev/null
    echo "Now on the $channel channel. Packages and system settings are not changed by a switch."
}

case ${1:-} in
    "") cat "$CHANNEL_FILE" 2>/dev/null || echo stable ;;
    stable | development) (($# == 1)) || die "$usage"; switch_to "$1" ;;
    tag) newest_tag "${2:-}" ;;
    -h | --help) echo "$usage" ;;
    *) die "$usage" ;;
esac
