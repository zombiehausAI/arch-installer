bk=$(ls -d /mnt/bk/dest/*/old-system-* 2>/dev/null | head -1)
echo "backup folder: $bk"
ls -la "$bk"
check "backup tar exists" test -s "$bk/system.tar.zst"
check "backup manifest exists" test -s "$bk/manifest"
check "restore.sh was copied" test -s "$bk/restore.sh"
check "the tar holds the old data" bash -c "dnf install -y -q zstd >/dev/null 2>&1; tar -I zstd -tf '$bk/system.tar.zst' | grep -q var/blob"
mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
check "old ext4 system is gone from the disk" bash -c "! test -e $CHECK/var/old-data"
enable_test_console
unmount_new
echo ">>> restoring the backup with restore.sh onto a blank partition"
target=$(readlink -f "$(part "$D2" 1)")
printf '%s\n%s\nn\n' "$target" "$target" | bash "$bk/restore.sh" || fail "restore.sh"
mount "$target" /mnt/s
check "restored: os-release" grep -q Debian /mnt/s/etc/os-release
check "restored: data identical" test "$(sha256sum /mnt/s/var/blob | cut -d' ' -f1)" = "$(cat /root/blob.sha)"
umount /mnt/s
check "restored filesystem has the old UUID" test "$(blkid -s UUID -o value "$target")" = "$(cat /root/old.uuid)"
check "restored filesystem has the old label" test "$(blkid -s LABEL -o value "$target")" = oldroot
