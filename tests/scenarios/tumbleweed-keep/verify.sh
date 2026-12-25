mount_new "$(part "$D0" 3)" "$(part "$D0" 2)"
verify_base_system tester
check "kept home: marker intact" grep -q precious "$CHECK/home/tester/MARKER"
mount -o subvolid=5 "$(part "$D0" 3)" /mnt/oldtop
check "old system set aside (@old-*)" bash -c "ls -d /mnt/oldtop/@old-*"
find /mnt/oldtop/@old-* -maxdepth 5 -name os-release -print 2>&1 | head
check "old system files kept" bash -c 'grep -qi opensuse $(find /mnt/oldtop/@old-* -maxdepth 6 -name os-release)'
check "arch-remove-old installed" test -x "$CHECK/usr/local/sbin/arch-remove-old"
umount /mnt/oldtop
enable_test_console
unmount_new
