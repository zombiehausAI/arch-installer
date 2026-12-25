mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
esp=$CHECK/boot/efi/EFI/Arch
ls -la "$esp"
check "shim is on the EFI partition" test -s "$esp/shimx64.efi"
check "MokManager is on the EFI partition" test -s "$esp/mmx64.efi"
check "signed GRUB image is there" test -s "$esp/grubx64.efi"
check "the signing key exists" test -s "$CHECK/etc/secure-boot/mok.crt.pem"
dnf install -y -q sbsigntools >/dev/null 2>&1
crt=$CHECK/etc/secure-boot/mok.crt.pem
check "GRUB is signed with our key" sbverify --cert "$crt" "$esp/grubx64.efi"
check "grub.efi is signed with our key" sbverify --cert "$crt" "$esp/grub.efi"
check "the kernel is signed with our key" sbverify --cert "$crt" "$CHECK/boot/vmlinuz-linux"
check "the sign hook is installed" test -f "$CHECK/etc/pacman.d/hooks/99-sign-boot.hook"
check "a key enrollment is pending (MokNew)" test -e /sys/firmware/efi/efivars/MokNew-605dab50-e046-4300-abb6-3dd810dd8b23
echo "MOKCERT_B64:$(base64 -w0 "$crt"):END"
enable_test_console
unmount_new
