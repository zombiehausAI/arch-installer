#!/usr/bin/env bash
# Installs the helper commands (arch-doctor, arch-rollback, arch-update, arch-apps, arch-desktop,
# arch-tools, arch-check-updates and its weekly timer) and the lists they use. arch-sign-boot and arch-remove-old are refreshed only if already installed.
# Used by the installer (--target the new system) and to update a system from an unpacked
# release:  sudo bash arch-installer/lib/install-tools.sh
# The same line installs the tools on any working Arch system, one this installer did not make.
# It then asks once about Arch Control, unless --target or --no-ui-offer is given.
set -euo pipefail

SRC=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
TARGET="" ui_offer=yes
if [[ ${1:-} == --no-ui-offer ]]; then ui_offer=no; fi
if [[ ${1:-} == --target ]]; then TARGET=${2:-}; fi
if [[ -z $TARGET && $EUID -ne 0 ]]; then exec sudo bash "$0" "$@"; fi

if [[ -z $TARGET && ! -f /etc/arch-release ]]; then
    echo "This is not an Arch Linux system (no /etc/arch-release); nothing was installed."
    exit 1
fi

PUT=()
put() { # put MODE SOURCE DESTINATION
    install -D -m "$1" "$SRC/$2" "$TARGET$3"
    PUT+=("$3")
    echo "  installed $3"
}
put 755 arch-doctor.sh /usr/local/sbin/arch-doctor
put 755 arch-rollback.sh /usr/local/sbin/arch-rollback
put 755 arch-update.sh /usr/local/bin/arch-update
put 755 arch-apps.sh /usr/local/bin/arch-apps
put 755 arch-tools.sh /usr/local/bin/arch-tools
put 755 arch-channel.sh /usr/local/bin/arch-channel
put 755 arch-desktop.sh /usr/local/bin/arch-desktop
put 755 arch-check-updates.sh /usr/local/bin/arch-check-updates
put 755 arch-settings.sh /usr/local/bin/arch-settings
put 755 arch-firewall.sh /usr/local/sbin/arch-firewall
put 755 arch-disks.sh /usr/local/sbin/arch-disks
put 644 arch-disks-change.sh /usr/local/lib/arch-installer/arch-disks-change.sh
put 755 arch-udev.sh /usr/local/bin/arch-udev
put 755 arch-timer.sh /usr/local/bin/arch-timer
put 755 arch-service.sh /usr/local/bin/arch-service
put 755 arch-portable.sh /usr/local/bin/arch-portable
# The timer is enabled for every user the first time only, so that
# "systemctl --global disable arch-check-updates.timer" survives a tools update.
timer=/usr/local/lib/systemd/user/arch-check-updates.timer
first_time=no
[[ -f $TARGET$timer ]] || first_time=yes
put 644 arch-check-updates.service "${timer%.timer}.service"
put 644 arch-check-updates.timer "$timer"
if [[ $first_time == yes ]]; then
    install -d "$TARGET/etc/systemd/user/timers.target.wants"
    ln -sf "$timer" "$TARGET/etc/systemd/user/timers.target.wants/arch-check-updates.timer"
    echo "  enabled the weekly update check (from the next login)"
fi
put 644 apps.sh /usr/local/lib/arch-installer/apps.sh
put 644 defaults.sh /usr/local/lib/arch-installer/defaults.sh
put 644 desktop.sh /usr/local/lib/arch-installer/desktop.sh
put 644 hyprland.sh /usr/local/lib/arch-installer/hyprland.sh
put 644 nvidia.sh /usr/local/lib/arch-installer/nvidia.sh
put 644 remove-apps.sh /usr/local/lib/arch-installer/remove-apps.sh
put 644 arch-pkg.sh /usr/local/lib/arch-installer/arch-pkg.sh
put 644 arch-pkg-ask.sh /usr/local/lib/arch-installer/arch-pkg-ask.sh
put 644 arch-portable-helper.sh /usr/local/lib/arch-installer/arch-portable-helper.sh
put 644 install-ui.sh /usr/local/lib/arch-installer/install-ui.sh
# A fork's defaults travel with its releases. /etc/arch-installer/defaults.conf is the user's.
if [[ -f $SRC/../defaults.conf ]]; then put 644 ../defaults.conf /usr/local/lib/arch-installer/defaults.conf; fi
if [[ -f $SRC/../VERSION ]]; then
    install -D -m 644 "$SRC/../VERSION" "$TARGET/usr/local/lib/arch-installer/VERSION"
    # A development pre-release keeps updating from development, however it got here.
    if grep -q -- '-dev-' "$SRC/../VERSION"; then
        install -d "$TARGET/etc/arch-installer"
        echo development > "$TARGET/etc/arch-installer/channel"
    fi
fi
if [[ -f $TARGET/usr/local/sbin/arch-sign-boot ]]; then put 755 sign-boot.sh /usr/local/sbin/arch-sign-boot; fi
if [[ -f $TARGET/usr/local/sbin/arch-remove-old ]]; then put 755 remove-old.sh /usr/local/sbin/arch-remove-old; fi
# For arch-channel, to remove what another release does not have.
printf '%s\n' "${PUT[@]}" > "$TARGET/usr/local/lib/arch-installer/installed-files"
if [[ -z $TARGET ]]; then
    for tool in paru snapper checkupdates; do
        command -v "$tool" >/dev/null || echo "Note: $tool is not installed; arch-update, arch-doctor and arch-rollback skip what needs it."
    done
fi
echo "Tools are at version $(cat "$TARGET/usr/local/lib/arch-installer/VERSION" 2>/dev/null || echo unknown)."
# A portable drive carries the whole installer; it is kept at the same release.
share=/usr/local/share/arch-installer
if [[ -z $TARGET && -d $share && -f $SRC/../arch-install.sh && $(readlink -f "$SRC/..") != "$share" ]]; then
    rm -rf "${share:?}/lib" "${share:?}/docs"
    for item in arch-install.sh arch-install.conf.example defaults.conf lib docs VERSION; do
        if [[ -e $SRC/../$item ]]; then cp -R "$SRC/../$item" "$share/"; fi
    done
    echo "  updated the installer in $share"
fi
# An installed Arch Control must match the commands it calls, however they were upgraded.
if [[ -z $TARGET && -d /usr/local/lib/arch-ui && -f $SRC/../VERSION ]] && ! cmp -s /usr/local/lib/arch-ui/VERSION "$SRC/../VERSION"; then
    echo "Updating Arch Control to match."
    bash "$SRC/install-ui.sh" || echo "Warning: Arch Control was not updated. Later: arch-tools --install-ui"
fi
if [[ -z $TARGET && $ui_offer == yes ]]; then
    bash "$SRC/install-ui.sh" --offer || echo "Warning: Arch Control was not installed. Later: arch-tools --install-ui"
fi
