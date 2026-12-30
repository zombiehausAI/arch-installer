#!/usr/bin/env bash
# Runs inside the live VM: sets up the scenario's disks, runs the installer, checks the result.
#   inside.sh SCENARIO LIVE
# LIVE is portable when this is a portable drive made by the installer, else an ISO's name.
set -uo pipefail

P=/root/p
SC=$P/scenarios/$1
LIVE=${2:-fedora}
# On a portable drive, what a user would run: the installer carried on it.
INSTALLER=$P/arch-install.sh
if [[ $LIVE == portable ]]; then INSTALLER=/usr/local/bin/arch-installer; fi
export P SC LIVE INSTALLER
D0=/dev/disk/by-id/virtio-testdisk0 D1=/dev/disk/by-id/virtio-testdisk1 D2=/dev/disk/by-id/virtio-testdisk2
export D0 D1 D2
# A USB disk, named for its place in the scenario's list.
U1=/dev/disk/by-id/usb-QEMU_QEMU_HARDDISK_testusb1-0:0
export U1

fail() { echo "RESULT: FAIL: $*"; exit 1; }
# shellcheck source=/dev/null
source "$P/scenarios/helpers.sh"

if [[ $LIVE == portable ]]; then
    check "running from a portable drive" test -f /etc/arch-installer/portable
    for _ in {1..60}; do
        if getent hosts archlinux.org >/dev/null && [[ ! -e /var/lib/pacman/db.lck ]]; then break; fi
        sleep 2
    done
    HOSTDRIVE=$(readlink -f /dev/disk/by-id/usb-QEMU_QEMU_HARDDISK_portablehost-0:0)
    HOSTTABLE=$(sfdisk -d "$HOSTDRIVE"; blkid -p "$HOSTDRIVE"[0-9]*)
fi

if [[ -f $SC/setup.sh ]]; then
    # shellcheck source=/dev/null
    source "$SC/setup.sh" || fail "setup.sh"
fi
sed "s|@D0@|$D0|g; s|@D1@|$D1|g; s|@D2@|$D2|g; s|@U1@|$U1|g" "$SC/answers.conf" > /root/answers.conf
echo ">>> running the installer"
# A scenario with a run.sh starts the installer itself.
if [[ -f $SC/run.sh ]]; then
    # shellcheck source=/dev/null
    source "$SC/run.sh" || fail "run.sh"
else
    bash "$INSTALLER" --config /root/answers.conf --unattended || fail "installer exited with $?"
fi
if [[ -f $SC/verify.sh ]]; then
    echo ">>> verifying"
    # shellcheck source=/dev/null
    source "$SC/verify.sh" || fail "verify.sh"
fi
if [[ $LIVE == portable ]]; then
    echo ">>> the drive the installer ran from"
    offered=$(bash -c 'source "$P/lib/common.sh"; source "$P/lib/live.sh"; source "$P/lib/detect.sh"
        find_live_system; list_disks')
    check "it is never offered" bash -c '! grep -qx "$1" <<< "$2"' _ "$HOSTDRIVE" "$offered"
    check "its partitions are as they were" test "$(sfdisk -d "$HOSTDRIVE"; blkid -p "$HOSTDRIVE"[0-9]*)" = "$HOSTTABLE"
    check "it is still a portable drive" test -f /etc/arch-installer/portable
fi
echo "RESULT: PASS"
