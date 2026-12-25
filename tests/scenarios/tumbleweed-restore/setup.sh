# First install Arch next to the Tumbleweed (set aside as @old-*), then the main run restores it.
source "$SC/../tumbleweed-keep/setup.sh"
sed "s|@D0@|$D0|g" "$SC/../tumbleweed-keep/answers.conf" > /root/keep.conf
echo ">>> first run: keep-layout install"
bash "$P/arch-install.sh" --config /root/keep.conf --unattended || fail "first install"
echo ">>> second run: restore"
