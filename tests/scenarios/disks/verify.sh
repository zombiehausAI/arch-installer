mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
check "arch-disks and its rules are installed" test -x "$CHECK/usr/local/sbin/arch-disks" -a -f "$CHECK/usr/local/lib/arch-installer/arch-disks-change.sh"
enable_test_console
unmount_new
