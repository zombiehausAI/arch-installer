# Not a scenario of its own: the drive run.sh --from-portable boots the others from.
# shellcheck shell=bash disable=SC2154
mount_new "$(part "$U1" 2)" "$(part "$U1" 1)"
check "the installer is carried along" test -x "$CHECK/usr/local/bin/arch-installer"
# For the tests only: the harness becomes root over the serial console without a second password.
echo 'tester ALL=(ALL) NOPASSWD: ALL' > "$CHECK/etc/sudoers.d/99-vm-tests"
chmod 440 "$CHECK/etc/sudoers.d/99-vm-tests"
enable_test_console
unmount_new
