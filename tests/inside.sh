#!/usr/bin/env bash
# Runs inside the live VM: sets up the scenario's disks, runs the installer, checks the result.
#   inside.sh SCENARIO
set -uo pipefail

P=/root/p
SC=$P/scenarios/$1
export P SC
D0=/dev/disk/by-id/virtio-testdisk0 D1=/dev/disk/by-id/virtio-testdisk1 D2=/dev/disk/by-id/virtio-testdisk2
export D0 D1 D2
# A USB disk, named for its place in the scenario's list.
U1=/dev/disk/by-id/usb-QEMU_QEMU_HARDDISK_testusb1-0:0
export U1

fail() { echo "RESULT: FAIL: $*"; exit 1; }
# shellcheck source=/dev/null
source "$P/scenarios/helpers.sh"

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
    bash "$P/arch-install.sh" --config /root/answers.conf --unattended || fail "installer exited with $?"
fi
if [[ -f $SC/verify.sh ]]; then
    echo ">>> verifying"
    # shellcheck source=/dev/null
    source "$SC/verify.sh" || fail "verify.sh"
fi
echo "RESULT: PASS"
