#!/usr/bin/env bash
# Runs installer scenarios in a KVM VM that only ever sees disk image files.
#   tests/run.sh [scenario ...]     (no names: every scenario)
# Needs: qemu-system-x86_64, qemu-img, OVMF, mkisofs, 7z, python3, /dev/kvm, and
# ~/vm-tests/images/{Fedora-Workstation-Live-45-1.4.x86_64.iso,tumbleweed.qcow2}.
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO=$(dirname "$HERE")
VMDIR=${VMDIR:-$HOME/vm-tests}
WORK=$VMDIR/work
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
    if [[ ! -f $WORK/boot/boot/x86_64/loader/linux ]]; then
        7z x -y -o"$WORK/boot" "$ISO" boot/x86_64/loader/linux boot/x86_64/loader/initrd >/dev/null
    fi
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

main() {
    local -a names=("$@") failed=()
    local name
    check_host
    build_payload
    if ((${#names[@]} == 0)); then
        # A folder without answers (explore) is a tool, not a scenario.
        for name in "$HERE"/scenarios/*/; do
            if [[ -f $name/answers.conf ]]; then names+=("$(basename "$name")"); fi
        done
    fi
    for name in "${names[@]}"; do
        [[ -d $HERE/scenarios/$name ]] || die "no scenario $name"
        echo "=== $name"
        if python3 -I "$HERE/drive.py" "$VMDIR" "$name"; then echo "--- $name: PASS"; else echo "--- $name: FAIL"; failed+=("$name"); fi
    done
    echo
    if ((${#failed[@]})); then echo "FAILED: ${failed[*]}"; exit 1; fi
    echo "All scenarios passed."
}

main "$@"
