mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
check "one btrfs for system and home (small disk)" test -d "$CHECK/home"
check "hostname set" grep -q archtest "$CHECK/etc/hostname"
check "timezone set" test "$(readlink "$CHECK/etc/localtime")" = /usr/share/zoneinfo/America/Chicago
check "home snapshots were asked for: config exists" test -f "$CHECK/etc/snapper/configs/home"
check "home snapshots: 1 daily, 1 weekly" bash -c "grep -q '^TIMELINE_LIMIT_DAILY=\"1\"' $CHECK/etc/snapper/configs/home && grep -q '^TIMELINE_LIMIT_WEEKLY=\"1\"' $CHECK/etc/snapper/configs/home && grep -q '^TIMELINE_LIMIT_HOURLY=\"0\"' $CHECK/etc/snapper/configs/home"
enable_test_console
unmount_new
