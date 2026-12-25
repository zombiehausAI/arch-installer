mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
check "separate home kept: marker intact" grep -q precious "$CHECK/home/tester/MARKER"
check "home drive keeps its UUID" test "$(blkid -s UUID -o value "$D1")" = "$(cat /root/home.uuid)"
check "ESP not reformatted (same volume ID)" test "$(blkid -s UUID -o value "$(part "$D0" 1)")" = "$(cat /root/esp.uuid)"
mkdir -p /mnt/oldtop && mount -o subvolid=5 "$(part "$D0" 3)" /mnt/oldtop
check "the old system was set aside as @old-*" bash -c "ls -d /mnt/oldtop/@old-*"
check "the old system's files are in there" bash -c "grep -rqi 'openSUSE' /mnt/oldtop/@old-*/*/etc/os-release /mnt/oldtop/@old-*/etc/os-release 2>/dev/null || find /mnt/oldtop/@old-* -maxdepth 6 -name os-release | head -1 | grep -q ."
umount /mnt/oldtop
enable_test_console
unmount_new
