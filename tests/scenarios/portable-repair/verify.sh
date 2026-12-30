# shellcheck shell=bash disable=SC2154
# The drive is built. Put something in /home, rename the computer, then repair.
SYS=$(part "$U1" 2) ESPDEV=$(part "$U1" 1)
mount_new "$SYS" "$ESPDEV"
echo precious > "$CHECK/home/tester/MARKER"
chown 1000:1000 "$CHECK/home/tester/MARKER"
echo kepthost > "$CHECK/etc/hostname"
touch "$CHECK/etc/from-the-first-system"
unmount_new

# A repair asks neither the drive's purpose nor the user name; the hostname comes from the drive.
grep -vE '^(username|hostname|portable)=' /root/answers.conf > /root/repair.conf

repair() {
    echo ">>> repairing"
    bash "$P/arch-install.sh" --repair --config /root/repair.conf --unattended "$@" || fail "repair exited with $?"
}

repair
mount_new "$SYS" "$ESPDEV"
check "the home is intact" grep -qx precious "$CHECK/home/tester/MARKER"
check "the hostname was kept" grep -qx kepthost "$CHECK/etc/hostname"
check "it is a new system" test ! -e "$CHECK/etc/from-the-first-system"
check "the drive is still marked portable" test -f "$CHECK/etc/arch-installer/portable"
# Now as a repair that failed halfway leaves it: the current system without its marker.
rm "$CHECK/etc/arch-installer/portable"
unmount_new
mkdir -p /mnt/top && mount -o subvolid=5 "$SYS" /mnt/top
check "the old system is kept" bash -c 'compgen -G "/mnt/top/@old-*/@/.snapshots/1/snapshot/etc/from-the-first-system"'
umount /mnt/top

echo "remove_old=yes" >> /root/repair.conf
repair
mount -o subvolid=5 "$SYS" /mnt/top
check "older systems were deleted when asked" bash -c '! compgen -G "/mnt/top/@old-*" && ! compgen -G "/mnt/top/@home-before-arch-*"'
umount /mnt/top
check "the internal disk is byte for byte unchanged" test "$(sha256sum "$(readlink -f "$D0")" | cut -d' ' -f1)" = "$(cat /root/internal.sum)"
efibootmgr > /root/entries.after
check "firmware boot entries are unchanged" diff /root/entries.before /root/entries.after
mount_new "$SYS" "$ESPDEV"
check "the home is still intact" grep -qx precious "$CHECK/home/tester/MARKER"
check "the hostname is still kept" grep -qx kepthost "$CHECK/etc/hostname"
enable_test_console
unmount_new
