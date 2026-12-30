#!/usr/bin/env bash
# Frees the space the VM tests use.
#   tests/clean.sh            remove disk images, firmware variables and sockets left by scenarios
#   tests/clean.sh --logs     also remove the logs and the kernel extracted from the ISO
#   tests/clean.sh --images   everything above, plus the downloaded ISO and Tumbleweed image
# Passing scenarios already remove their own disks; failed ones keep theirs for a look.
set -euo pipefail

VMDIR=${VMDIR:-$HOME/vm-tests}
# work-portable is that of run.sh --from-portable.
WORKS=("$VMDIR/work" "$VMDIR/work-portable")

# -f: the name is longer than the 15 characters -x can see.
if pgrep -f '^qemu-system-x86_64 ' >/dev/null; then
    echo "A VM is still running; wait for it to finish first." >&2
    exit 1
fi
shopt -s nullglob
files=()
for work in "${WORKS[@]}"; do
    files+=("$work"/*.qcow2 "$work"/*-vars.fd "$work"/*.sock "$work"/payload-*.iso)
    case ${1:-} in
        --logs | --images) files+=("$work"/*.log "$work"/boot*/) ;;
    esac
done
if [[ ${1:-} == --images ]]; then files+=("$VMDIR"/images/*); fi
((${#files[@]})) || { echo "Nothing to remove."; exit 0; }
du -shc "${files[@]}" | tail -1
rm -rf -- "${files[@]}"
echo "Removed ${#files[@]} items."
