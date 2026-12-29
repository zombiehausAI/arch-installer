#!/usr/bin/env bash
# Installed as arch-tools. Checks for a newer release of this installer and updates the helper
# commands (arch-doctor, arch-update, arch-apps, ...) from it. It changes only those commands,
# their lists and the weekly update check units, nothing else on the system. The download is checked against the SHA-256 published
# with the release. A fork sets update_repo=owner/name in its defaults.conf. arch-channel
# chooses between the released versions and the development pre-releases.
#   arch-tools [check|update] [--file TARBALL]   (--file: use a tarball you downloaded)
#   arch-tools [update] --install-ui             (adds or repairs Arch Control)
# update asks once whether you want Arch Control, and keeps it current if it is installed.
set -euo pipefail

DIR=/usr/local/lib/arch-installer
die() { echo "ERROR: $*" >&2; exit 1; }
# shellcheck source=/dev/null
source "$DIR/defaults.sh"
load_defaults /etc/arch-installer/defaults.conf "$DIR/defaults.conf"
REPO=${ANSWERS[update_repo]:-zombiehausAI/arch-installer}
[[ $REPO =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "update_repo must be owner/name, not: $REPO"
usage="Usage: arch-tools [check|update] [--file TARBALL] [--install-ui]"
cmd="" file="" want_ui=no
while (($#)); do
    case $1 in
        check | update) cmd=$1 ;;
        --file) file=${2:-}; [[ -n $file ]] || die "$usage"; shift ;;
        --install-ui) want_ui=yes ;;
        *) echo "$usage"; exit 1 ;;
    esac
    shift
done
add_ui() { sudo bash "$DIR/install-ui.sh" --repo "$REPO"; }
# --install-ui on its own only adds the app.
if [[ -z $cmd && $want_ui == yes ]]; then add_ui; exit; fi
cmd=${cmd:-check}
[[ $want_ui == no || $cmd == update ]] || die "--install-ui goes on its own or with update."
# Nothing newer to install: still do what update was asked to do about the app.
up_to_date() {
    if [[ $cmd == update && $want_ui == yes ]]; then add_ui
    elif [[ $cmd == update && ! -d /usr/local/lib/arch-ui && ! -e /etc/arch-installer/no-ui && -t 0 ]]; then
        sudo bash "$DIR/install-ui.sh" --offer --repo "$REPO"
    fi
    exit 0
}

have=$(cat "$DIR/VERSION" 2>/dev/null || echo unknown)
tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT

if [[ -z $file ]]; then
    channel=$(cat /etc/arch-installer/channel 2>/dev/null || echo stable)
    tag=$(arch-channel tag "$channel") || tag=""
    [[ -n $tag ]] || { echo "Could not find the latest release (no network, or no release yet)."; exit 1; }
    latest=${tag#v}
    [[ $channel == stable ]] || echo "Channel:         $channel"
    echo "Installed tools: $have"
    echo "Latest release:  $latest"
    if [[ $have == "$latest" ]]; then echo "Up to date."; up_to_date; fi
    # On the development channel any other build counts, older ones too.
    if [[ $channel == stable && $have != unknown && $(printf '%s\n%s\n' "$have" "$latest" | sort -V | tail -n 1) == "$have" ]]; then
        echo "The installed tools are newer than the latest release."; up_to_date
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
release=$tmp/arch-installer/lib
had_ui=no
if [[ -d /usr/local/lib/arch-ui ]]; then had_ui=yes; fi
# The new release's install-tools.sh asks about the app, unless it was asked for already.
offer=()
if [[ $want_ui == yes ]]; then offer=(--no-ui-offer); fi
sudo bash "$release/install-tools.sh" "${offer[@]}"
# install-tools.sh brings Arch Control along itself; an older release's does not.
if [[ $want_ui == yes ]] || { [[ $had_ui == yes ]] && ! cmp -s /usr/local/lib/arch-ui/VERSION "$release/../VERSION"; }; then
    sudo bash "$release/install-ui.sh" --repo "$REPO" \
        || echo "Warning: Arch Control was not updated. Later: arch-tools --install-ui"
fi
