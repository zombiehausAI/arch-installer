# An openSUSE-style system on its own btrfs partition, and a btrfs home on a second drive.
need_tools
make_base_disk "$D0"
mkfs.btrfs -q -f "$(part "$D0" 3)"
mount -o subvolid=5 "$(part "$D0" 3)" /mnt/s 2>/dev/null || { mkdir -p /mnt/s; mount -o subvolid=5 "$(part "$D0" 3)" /mnt/s; }
btrfs subvolume create /mnt/s/@ >/dev/null
mkdir -p /mnt/s/@/.snapshots/1
btrfs subvolume create /mnt/s/@/.snapshots >/dev/null 2>&1 || true
btrfs subvolume create /mnt/s/@/.snapshots/1/snapshot >/dev/null
fake_system /mnt/s/@/.snapshots/1/snapshot "openSUSE Tumbleweed"
btrfs subvolume set-default "$(btrfs subvolume show /mnt/s/@/.snapshots/1/snapshot | awk '/Subvolume ID:/ {print $3}')" /mnt/s
umount /mnt/s
blkid -s UUID -o value "$(part "$D0" 1)" > /root/esp.uuid
mkfs.btrfs -q -f -L oldhome "$D1"
mount -o subvolid=5 "$D1" /mnt/s
btrfs subvolume create /mnt/s/@home >/dev/null
make_marker_home /mnt/s/@home
umount /mnt/s
blkid -s UUID -o value "$D1" > /root/home.uuid
