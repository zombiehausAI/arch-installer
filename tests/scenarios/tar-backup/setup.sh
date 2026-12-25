need_tools
make_base_disk "$D0"
mkfs.ext4 -q -L oldroot "$(part "$D0" 3)"
mkdir -p /mnt/s && mount "$(part "$D0" 3)" /mnt/s
fake_system /mnt/s "Debian GNU/Linux 13"
sha256sum /mnt/s/var/blob | cut -d' ' -f1 > /root/blob.sha
umount /mnt/s
blkid -s UUID -o value "$(part "$D0" 3)" > /root/old.uuid
# The backup goes to a second drive that is not erased.
mkfs.ext4 -q -L backups "$D1"
mkdir -p /mnt/bk && mount "$D1" /mnt/bk && mkdir -p /mnt/bk/dest
# A blank partition to restore onto later.
sgdisk -Z "$D2" >/dev/null && sgdisk -n1:0:0 -t1:8300 "$D2" >/dev/null && partprobe "$D2" && udevadm settle
