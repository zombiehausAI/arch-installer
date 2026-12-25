top=/mnt/top
mkdir -p "$top"
mount -o subvolid=5 "$(part "$D0" 3)" "$top"
echo "default: $(btrfs subvolume get-default "$top")"
ls -a "$top"
check "default subvolume is the snapshot again" bash -c "btrfs subvolume get-default $top | grep -q '@/.snapshots/1/snapshot'"
check "the Arch system was moved to @arch-*" bash -c "ls -d $top/@arch-*"
check "the manifest folder became @restored-*" bash -c "ls -d $top/@restored-*"
check "no @old-* left" bash -c "! ls -d $top/@old-*"
check "home marker intact" grep -q precious "$top/@/home/tester/MARKER"
umount "$top"
mkdir -p /mnt/r
mount "$(part "$D0" 3)" /mnt/r
check "openSUSE is the root again" grep -qi opensuse /mnt/r/etc/os-release
check "its kernel is there" bash -c "ls /mnt/r/boot/vmlinuz* /mnt/r/usr/lib/modules/*/vmlinuz"
umount /mnt/r
mkdir -p /mnt/e
mount "$(part "$D0" 2)" /mnt/e
echo "ESP: $(ls /mnt/e/EFI)"
check "ESP has the old EFI files" test -d /mnt/e/EFI
umount /mnt/e
