need_tools
make_base_disk "$D0"
mkfs.ext4 -q -L oldroot "$(part "$D0" 3)"
mkdir -p /mnt/s && mount "$(part "$D0" 3)" /mnt/s
fake_system /mnt/s "Debian GNU/Linux 13"
umount /mnt/s
# A btrfs home across two whole drives (no partition tables).
mkfs.btrfs -q -f -L bighome ${HOME_DRIVES:-$D1 $D2}
btrfs device scan >/dev/null
mount "$D1" /mnt/s
btrfs subvolume create /mnt/s/@home >/dev/null
make_marker_home /mnt/s/@home
umount /mnt/s
blkid -s UUID -o value "$D1" > /root/home.uuid
