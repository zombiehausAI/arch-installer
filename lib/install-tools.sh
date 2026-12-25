#!/usr/bin/env bash
# Installs the helper commands (arch-doctor, arch-rollback, arch-update, arch-apps, arch-tools) and
# the lists they use. arch-sign-boot and arch-remove-old are refreshed only if already installed.
# Used by the installer (--target the new system) and to update a system from an unpacked
# release:  sudo bash arch-installer/lib/install-tools.sh
set -euo pipefail

SRC=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
TARGET=""
if [[ ${1:-} == --target ]]; then TARGET=${2:-}; fi
if [[ -z $TARGET && $EUID -ne 0 ]]; then exec sudo bash "$0" "$@"; fi

put() { # put MODE SOURCE DESTINATION
    install -D -m "$1" "$SRC/$2" "$TARGET$3"
    echo "  installed $3"
}
put 755 arch-doctor.sh /usr/local/sbin/arch-doctor
put 755 arch-rollback.sh /usr/local/sbin/arch-rollback
put 755 arch-update.sh /usr/local/bin/arch-update
put 755 arch-apps.sh /usr/local/bin/arch-apps
put 755 arch-tools.sh /usr/local/bin/arch-tools
put 644 apps.sh /usr/local/lib/arch-installer/apps.sh
if [[ -f $SRC/../VERSION ]]; then
    install -D -m 644 "$SRC/../VERSION" "$TARGET/usr/local/lib/arch-installer/VERSION"
fi
if [[ -f $TARGET/usr/local/sbin/arch-sign-boot ]]; then put 755 sign-boot.sh /usr/local/sbin/arch-sign-boot; fi
if [[ -f $TARGET/usr/local/sbin/arch-remove-old ]]; then put 755 remove-old.sh /usr/local/sbin/arch-remove-old; fi
echo "Tools are at version $(cat "$TARGET/usr/local/lib/arch-installer/VERSION" 2>/dev/null || echo unknown)."
