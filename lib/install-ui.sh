#!/usr/bin/env bash
# Installs Arch Control (the optional app and update tray icon) from the release matching these tools.
# Used by the installer (--target the new system) and by arch-tools. The download is checked
# against the SHA-256 published with the release.
#   install-ui.sh [--target DIR] [--repo owner/name] [--file TARBALL]
#   install-ui.sh --offer   (asks once whether to install it; a no is remembered)
set -euo pipefail

die() { echo "ERROR: $*" >&2; exit 1; }
SRC=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
TARGET="" REPO="" file="" offer=no
while (($#)); do
    if [[ $1 == --offer ]]; then offer=yes; shift; continue; fi
    (($# >= 2)) || die "$1 needs a value."
    case $1 in
        --target) TARGET=$2 ;;
        --repo) REPO=$2 ;;
        --file) file=$2 ;;
        *) die "Unknown option: $1" ;;
    esac
    shift 2
done
# A no to the question, here or during the install, is kept in this file.
declined=$TARGET/etc/arch-installer/no-ui
if [[ $offer == yes ]]; then
    # Only with a desktop and someone to answer; otherwise nothing is recorded.
    [[ ! -e /usr/local/lib/arch-ui && ! -e $declined && -t 0 ]] || exit 0
    [[ $(systemctl get-default) == graphical.target && $(uname -m) == x86_64 ]] || exit 0
    echo
    answer=""
    until [[ $answer =~ ^([Yy]([Ee][Ss])?|[Nn][Oo]?)$ ]]; do
        read -rp "Install Arch Control, a small app for the health check, updates, apps and desktops? [y/n]: " answer || exit 0
    done
    if [[ $answer == [Nn]* ]]; then
        install -d "${declined%/*}"
        echo "Declined. Delete this file to be asked again, or run: arch-tools --install-ui" > "$declined"
        echo "Not asking again. To add it later: arch-tools --install-ui"
        exit 0
    fi
fi
if [[ -z $REPO ]]; then
    # shellcheck source=/dev/null
    source "$SRC/defaults.sh"
    load_defaults /etc/arch-installer/defaults.conf "$SRC/../defaults.conf" "$SRC/defaults.conf"
    REPO=${ANSWERS[update_repo]:-zombiehausAI/arch-installer}
fi
[[ $(uname -m) == x86_64 ]] || die "Arch Control is built for x86_64 only."
[[ $REPO =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "The repository must be owner/name, not: $REPO"
# VERSION is beside the installed scripts, and one folder up in a release.
version=$(cat "$SRC/VERSION" 2>/dev/null || cat "$SRC/../VERSION" 2>/dev/null) || die "No VERSION file."

tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT
asset=arch-ui-linux-x64.tar.gz
if [[ -n $file ]]; then
    cp "$file" "$tmp/$asset"
else
    base=https://github.com/$REPO/releases/download/v$version
    curl -fsSL --max-time 600 -o "$tmp/$asset" "$base/$asset" || die "Release v$version has no $asset (or no network)."
    curl -fsSL --max-time 30 -o "$tmp/$asset.sha256" "$base/$asset.sha256" || die "Release v$version publishes no checksum for it."
    (cd "$tmp" && sha256sum -c "$asset.sha256" >/dev/null) || die "The download does not match its checksum."
fi
tar -xzf "$tmp/$asset" -C "$tmp" --no-same-owner
[[ -f $tmp/arch-ui/arch-ui ]] || die "That is not an Arch Control archive."

# The web view it draws with, the notification and tray libraries, and pkexec for the password box.
in_system() { if [[ -n $TARGET ]]; then arch-chroot "$TARGET" "$@"; else "$@"; fi; }
in_system pacman -S --needed --noconfirm webkit2gtk-4.1 libnotify polkit libayatana-appindicator \
    || die "Could not install the packages it needs. Update the system (arch-update), then: arch-tools --install-ui"

dest=$TARGET/usr/local/lib/arch-ui
rm -rf "${dest:?}"
install -d "$TARGET/usr/local/lib" "$TARGET/usr/local/bin" "$TARGET/usr/local/share/applications" "$TARGET/etc/xdg/autostart"
cp -R "$tmp/arch-ui" "$dest"
chmod -R u=rwX,go=rX "$dest"
chmod 755 "$dest/arch-ui"
echo "$version" > "$dest/VERSION"
rm -f "$declined"
ln -sfn /usr/local/lib/arch-ui/arch-ui "$TARGET/usr/local/bin/arch-ui"
printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=Arch Control' 'Comment=Health check, updates, apps and desktops' \
    'Exec=/usr/local/bin/arch-ui' 'Icon=utilities-system-monitor' 'Categories=System;' 'Terminal=false' \
    > "$TARGET/usr/local/share/applications/arch-ui.desktop"
# Brings the tray icon back at login while updates are waiting; otherwise it exits at once.
printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=Arch Control updates' \
    'Exec=/usr/local/bin/arch-ui --tray' 'NoDisplay=true' 'Terminal=false' \
    > "$TARGET/etc/xdg/autostart/arch-ui-tray.desktop"
echo "Arch Control $version installed."
