#!/usr/bin/env bash
# Installed as arch-tools. Checks for a newer release of this installer and updates the helper
# commands (arch-doctor, arch-update, arch-apps, ...) from it. It changes only those commands,
# their lists and the weekly update check units, nothing else on the system. The download is checked against the SHA-256 published
# with the release. A fork sets update_repo=owner/name in its defaults.conf.
#   arch-tools [check|update] [--file TARBALL]   (--file: use a tarball you downloaded)
set -euo pipefail

DIR=/usr/local/lib/arch-installer
die() { echo "ERROR: $*" >&2; exit 1; }
# shellcheck source=/dev/null
source "$DIR/defaults.sh"
load_defaults /etc/arch-installer/defaults.conf "$DIR/defaults.conf"
REPO=${ANSWERS[update_repo]:-zombiehausAI/arch-installer}
[[ $REPO =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "update_repo must be owner/name, not: $REPO"
cmd=${1:-check}
file=""
if [[ ${2:-} == --file ]]; then file=${3:-}; fi
case $cmd in check|update) ;; *) echo "Usage: arch-tools [check|update] [--file TARBALL]"; exit 1 ;; esac

have=$(cat "$DIR/VERSION" 2>/dev/null || echo unknown)
tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT

if [[ -z $file ]]; then
    tag=$(curl -fsSL --max-time 15 "https://api.github.com/repos/$REPO/releases/latest" \
        | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1) || tag=""
    [[ -n $tag ]] || { echo "Could not find the latest release (no network, or no release yet)."; exit 1; }
    latest=${tag#v}
    echo "Installed tools: $have"
    echo "Latest release:  $latest"
    if [[ $have == "$latest" ]]; then echo "Up to date."; exit 0; fi
    if [[ $have != unknown && $(printf '%s\n%s\n' "$have" "$latest" | sort -V | tail -n 1) == "$have" ]]; then
        echo "The installed tools are newer than the latest release."; exit 0
    fi
    [[ $cmd == update ]] || { echo "Update available. Run: arch-tools update"; exit 0; }
    base=https://github.com/$REPO/releases/download/$tag
    curl -fsSL --max-time 120 -o "$tmp/arch-installer.tar.gz" "$base/arch-installer.tar.gz"
    curl -fsSL --max-time 30 -o "$tmp/arch-installer.tar.gz.sha256" "$base/arch-installer.tar.gz.sha256" \
        || { echo "This release publishes no checksum, so it is not installed."; exit 1; }
    (cd "$tmp" && sha256sum -c arch-installer.tar.gz.sha256 >/dev/null) \
        || { echo "The download does not match its checksum. Nothing was installed."; exit 1; }
else
    [[ $cmd == update ]] || { echo "--file goes with update."; exit 1; }
    cp "$file" "$tmp/arch-installer.tar.gz"
fi
tar -xzf "$tmp/arch-installer.tar.gz" -C "$tmp"
[[ -f $tmp/arch-installer/lib/install-tools.sh ]] || { echo "That is not an arch-installer release."; exit 1; }
sudo bash "$tmp/arch-installer/lib/install-tools.sh"
