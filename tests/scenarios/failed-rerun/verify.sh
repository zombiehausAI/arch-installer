mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
check "one btrfs for system and home (small disk)" test -d "$CHECK/home"
check "hostname set" grep -q archtest "$CHECK/etc/hostname"
check "timezone set" test "$(readlink "$CHECK/etc/localtime")" = /usr/share/zoneinfo/America/Chicago
enable_test_console
unmount_new
