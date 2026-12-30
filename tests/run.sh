#!/usr/bin/env bash
# Runs installer scenarios in a KVM VM that only ever sees disk image files.
#   tests/run.sh [scenario ...]     (no names: every scenario)
#   tests/run.sh --from-portable [scenario ...]
# --from-portable: first makes a portable drive from your working copy, then runs each scenario
# from that drive instead of the Fedora ISO. PORTABLE_BASE=keep reuses the drive made last time.
# Needs: qemu-system-x86_64, qemu-img, OVMF, mkisofs, 7z, python3, /dev/kvm, and
# ~/vm-tests/images/{Fedora-Workstation-Live-45-1.4.x86_64.iso,tumbleweed.qcow2}, and for the
# live-arch and live-debian scenarios archlinux-x86_64.iso and debian-live-standard.iso.
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO=$(dirname "$HERE")
VMDIR=${VMDIR:-$HOME/vm-tests}
FROM_PORTABLE=""
if [[ ${1:-} == --from-portable ]]; then FROM_PORTABLE=yes; shift; fi
export FROM_PORTABLE
WORK=$VMDIR/work${FROM_PORTABLE:+-portable}
ISO=$VMDIR/images/Fedora-Workstation-Live-45-1.4.x86_64.iso

die() { echo "error: $*" >&2; exit 1; }

check_host() {
    local tool
    for tool in qemu-system-x86_64 qemu-img mkisofs 7z python3 virt-fw-vars; do
        command -v "$tool" >/dev/null || die "missing $tool (Arch: pacman -S qemu-desktop edk2-ovmf swtpm cdrtools 7zip virt-firmware python)"
    done
    [[ -w /dev/kvm ]] || die "/dev/kvm is not usable"
    [[ -f $ISO ]] || die "missing $ISO"
    mkdir -p "$WORK"
}

# One ISO carrying the repo and every scenario; the VM mounts it by label.
build_payload() {
    local stage=$WORK/payload-$$
    rm -rf "$stage"
    mkdir -p "$stage"
    cp -a "$REPO/arch-install.sh" "$REPO/lib" "$REPO/VERSION" "$REPO/arch-install.conf.example" "$REPO/defaults.conf" "$stage/"
    cp -a "$HERE/inside.sh" "$HERE/scenarios" "$stage/"
    export PAYLOAD=$WORK/payload-$$.iso   # one per run, so several runs can go in parallel
    mkisofs -quiet -V ARCHTEST -J -r -o "$PAYLOAD" "$stage"
    rm -rf "$stage"
    trap 'rm -f "$PAYLOAD"' EXIT
}

run_scenario() {
    echo "=== $1"
    if python3 -I "$HERE/drive.py" "$VMDIR" "$1"; then echo "--- $1: PASS"; return 0; fi
    echo "--- $1: FAIL"
    return 1
}

make_portable_drive() {
    if [[ ${PORTABLE_BASE:-} == keep && -f $WORK/drive-base.qcow2 ]]; then return; fi
    rm -f "$WORK/drive-base.qcow2"
    run_scenario portable-base || die "could not make the portable drive; see $WORK/portable-base.log"
}

main() {
    local -a names=("$@") failed=()
    local name
    check_host
    build_payload
    if ((${#names[@]} == 0)); then
        # A folder without answers (explore) is a tool, not a scenario.
        for name in "$HERE"/scenarios/*/; do
            # portable-base only makes the drive for --from-portable.
            if [[ -f $name/answers.conf && $(basename "$name") != portable-base ]]; then names+=("$(basename "$name")"); fi
        done
    fi
    for name in "${names[@]}"; do
        [[ -d $HERE/scenarios/$name ]] || die "no scenario $name"
    done
    if [[ -n $FROM_PORTABLE ]]; then make_portable_drive; fi
    for name in "${names[@]}"; do
        # These are about another live system.
        if [[ -n $FROM_PORTABLE && -f $HERE/scenarios/$name/not-from-portable ]]; then
            echo "--- $name: skipped (needs its own live system)"
            continue
        fi
        run_scenario "$name" || failed+=("$name")
    done
    echo
    if ((${#failed[@]})); then echo "FAILED: ${failed[*]}"; exit 1; fi
    echo "All scenarios passed."
}

main "$@"
