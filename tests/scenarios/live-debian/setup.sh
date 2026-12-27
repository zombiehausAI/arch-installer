# The live stick is a USB disk here: it must not be among the disks the installer offers.
# (shellcheck: P, D0 come from inside.sh)
offered=$(bash -c 'source "$P/lib/common.sh"; source "$P/lib/live.sh"; source "$P/lib/detect.sh"
    find_live_system; echo "live=$LIVE_DISKS"; list_disks')
echo "$offered"
stick=$(sed -n 's/^live= *\([^ ]*\).*/\1/p' <<< "$offered")
check "the live stick was found" test -b "$stick"
check "the live stick is not offered" bash -c '! grep -qx "$1" <<< "$2"' _ "$stick" "$offered"
check "the test disk is offered" grep -qx "$(readlink -f "$D0")" <<< "$offered"
