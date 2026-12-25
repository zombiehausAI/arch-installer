mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
check "ext4 home kept: marker intact" grep -q precious "$CHECK/home/tester/MARKER"
check "home is still ext4" test "$(findmnt -no FSTYPE "$CHECK/home")" = ext4
check "home partition keeps its UUID" test "$(blkid -s UUID -o value "$(part "$D1" 1)")" = "$(cat /root/home.uuid)"
check "home partition keeps its label" test "$(blkid -s LABEL -o value "$(part "$D1" 1)")" = ext4home
check "old system was erased" bash -c "! test -e $CHECK/var/old-data"
enable_test_console
unmount_new
