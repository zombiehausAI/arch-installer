#!/usr/bin/env bash
# Installs Arch Control (the optional app and update tray icon) from the release matching these tools.
# Used by the installer (--target the new system) and by arch-tools. The download is checked
# against the SHA-256 published with the release.
#   install-ui.sh [--target DIR] [--repo owner/name] [--file TARBALL]
#   install-ui.sh --offer   (asks once whether to install it; a no is remembered)
#   install-ui.sh --unpack DIR [--file TARBALL]   only downloads, checks and unpacks into DIR
set -euo pipefail

die() { echo "ERROR: $*" >&2; exit 1; }
SRC=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
TARGET="" REPO="" file="" offer=no unpack=""
while (($#)); do
    if [[ $1 == --offer ]]; then offer=yes; shift; continue; fi
    (($# >= 2)) || die "$1 needs a value."
    case $1 in
        --target) TARGET=$2 ;;
        --repo) REPO=$2 ;;
        --file) file=$2 ;;
        --unpack) unpack=$2 ;;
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
# For the graphical installer, which runs it from a folder and installs nothing.
if [[ -n $unpack ]]; then
    [[ ! -e $unpack ]] || die "$unpack is there already."
    mv "$tmp/arch-ui" "$unpack"
    chmod 755 "$unpack/arch-ui"
    exit 0
fi

# The web view it draws with, the notification and tray libraries, pkexec for the password box, and
# what searching and building AUR packages need.
in_system() { if [[ -n $TARGET ]]; then arch-chroot "$TARGET" "$@"; else "$@"; fi; }
in_system pacman -S --needed --noconfirm webkit2gtk-4.1 libnotify polkit libayatana-appindicator pacman-contrib git base-devel archlinux-appstream-data \
    || die "Could not install the packages it needs. Update the system (arch-update), then: arch-tools --install-ui"

dest=$TARGET/usr/local/lib/arch-ui
install -d "$TARGET/usr/local/lib" "$TARGET/usr/local/bin" "$TARGET/usr/local/share/applications" "$TARGET/etc/xdg/autostart"
# Made beside the old one and swapped in: the app may be open, updating itself.
rm -rf "${dest:?}.new"
cp -R "$tmp/arch-ui" "$dest.new"
chmod -R u=rwX,go=rX "$dest.new"
chmod 755 "$dest.new/arch-ui"
echo "$version" > "$dest.new/VERSION"
rm -rf "${dest:?}"
mv "$dest.new" "$dest"
# Its icon goes in the icon theme, for the menu, the tray and the password box.
if [[ -f $dest/arch-control.svg ]]; then
    install -D -m 644 "$dest/arch-control.svg" "$TARGET/usr/local/share/icons/hicolor/scalable/apps/arch-control.svg"
fi
rm -f "$declined"
ln -sfn /usr/local/lib/arch-ui/arch-ui "$TARGET/usr/local/bin/arch-ui"
printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=Arch Control' 'Comment=Health check, updates, apps and desktops' \
    'Exec=/usr/local/bin/arch-ui' 'Icon=arch-control' 'Categories=System;' 'Terminal=false' \
    > "$TARGET/usr/local/share/applications/arch-ui.desktop"
# The root helper of the package screen, and the text of its password box. auth_admin_keep: one
# password covers the steps of one "Apply".
install -D -m 755 "$SRC/arch-pkg.sh" "$TARGET/usr/local/sbin/arch-pkg"
install -d "$TARGET/usr/share/polkit-1/actions"
cat > "$TARGET/usr/share/polkit-1/actions/local.arch-control.pkg.policy" <<'POLICY'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE policyconfig PUBLIC "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/PolicyKit/1.0/policyconfig.dtd">
<policyconfig>
  <action id="local.arch-control.pkg">
    <description>Install and remove packages</description>
    <message>Arch Control wants to change the installed software</message>
    <icon_name>arch-control</icon_name>
    <defaults>
      <allow_any>auth_admin</allow_any>
      <allow_inactive>auth_admin</allow_inactive>
      <allow_active>auth_admin_keep</allow_active>
    </defaults>
    <annotate key="org.freedesktop.policykit.exec.path">/usr/local/sbin/arch-pkg</annotate>
  </action>
</policyconfig>
POLICY
# Never covered by an earlier password: its own program, with its own rule.
install -m 755 "$SRC/arch-pkg-ask.sh" "$TARGET/usr/local/sbin/arch-pkg-ask"
cat > "$TARGET/usr/share/polkit-1/actions/local.arch-control.ask.policy" <<'POLICY'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE policyconfig PUBLIC "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/PolicyKit/1.0/policyconfig.dtd">
<policyconfig>
  <action id="local.arch-control.ask">
    <description>Turn the firewall off, add a device rule, make a system timer or change disks</description>
    <message>Arch Control wants to make a change that needs your password every time</message>
    <icon_name>arch-control</icon_name>
    <defaults>
      <allow_any>auth_admin</allow_any>
      <allow_inactive>auth_admin</allow_inactive>
      <allow_active>auth_admin</allow_active>
    </defaults>
    <annotate key="org.freedesktop.policykit.exec.path">/usr/local/sbin/arch-pkg-ask</annotate>
  </action>
</policyconfig>
POLICY
# The Portable drive screen: it erases drives, so its helper is a program of its own and asks
# for the password every time.
install -m 755 "$SRC/arch-portable-helper.sh" "$TARGET/usr/local/sbin/arch-portable-helper"
cat > "$TARGET/usr/share/polkit-1/actions/local.arch-control.portable.policy" <<'POLICY'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE policyconfig PUBLIC "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/PolicyKit/1.0/policyconfig.dtd">
<policyconfig>
  <action id="local.arch-control.portable">
    <description>Make or repair a portable Arch drive</description>
    <message>Arch Control wants to erase or repair a USB drive</message>
    <icon_name>arch-control</icon_name>
    <defaults>
      <allow_any>auth_admin</allow_any>
      <allow_inactive>auth_admin</allow_inactive>
      <allow_active>auth_admin</allow_active>
    </defaults>
    <annotate key="org.freedesktop.policykit.exec.path">/usr/local/sbin/arch-portable-helper</annotate>
  </action>
</policyconfig>
POLICY
# Brings the tray icon back at login while updates are waiting; otherwise it exits at once.
printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=Arch Control updates' \
    'Exec=/usr/local/bin/arch-ui --tray' 'Icon=arch-control' 'NoDisplay=true' 'Terminal=false' \
    > "$TARGET/etc/xdg/autostart/arch-ui-tray.desktop"
# KDE rebuilds its menu when a folder changes, which rewriting a file in it does not count as.
touch "$TARGET/usr/local/share/applications"
echo "Arch Control $version installed."
if [[ -z $TARGET ]]; then echo "If it is open now, close and reopen it to use this version."; fi
