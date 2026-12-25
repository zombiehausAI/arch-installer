mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
check "home spanning two drives: marker intact" grep -q precious "$CHECK/home/tester/MARKER"
check "home still spans both drives" bash -c "test \$(btrfs filesystem show $CHECK/home | grep -c devid) = 2"
check "home UUID unchanged" test "$(blkid -s UUID -o value "$D1")" = "$(cat /root/home.uuid)"
check "drive 1 still has no partition table" test -z "$(lsblk -dno PTTYPE "$D1")"
check "drive 2 still has no partition table" test -z "$(lsblk -dno PTTYPE "$D2")"
enable_test_console
unmount_new
