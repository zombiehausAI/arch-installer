# shellcheck shell=bash disable=SC2154
mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
check "hostname set" grep -qx archtest "$CHECK/etc/hostname"
check "home snapshots, as answered" test -f "$CHECK/etc/snapper/configs/home"
check "the answered password works" bash -c "hash=\$(awk -F: '\$1 == \"tester\" {print \$2}' $CHECK/etc/shadow); [[ \$(openssl passwd -6 -salt \"\$(cut -d\$ -f3 <<< \"\$hash\")\" testpass) == \"\$hash\" ]]"
enable_test_console
unmount_new
