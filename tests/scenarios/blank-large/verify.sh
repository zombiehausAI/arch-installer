mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
sz() { lsblk -bdno SIZE "$(part "$D0" "$1")"; }
check "ESP is 488M" test "$(sz 1)" = $((488 * 1024 * 1024))
check "swap is 61035M" test "$(sz 2)" = $((61035 * 1024 * 1024))
check "system is 244140M" test "$(sz 3)" = $((244140 * 1024 * 1024))
check "home partition exists" test -b "$(part "$D0" 4)"
check "home spans both disks" bash -c "test \$(btrfs filesystem show $CHECK/home | grep -c devid) = 2"
check "home is @home" bash -c "findmnt -no OPTIONS $CHECK/home | grep -q subvol=/@home"
check "no home snapshots unless asked" bash -c "! test -e $CHECK/etc/snapper/configs/home"
enable_test_console
unmount_new
