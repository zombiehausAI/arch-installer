# The Tumbleweed image has @/home on the system partition. Give it a user and a marker file.
top=/mnt/oldtop
mkdir -p "$top"
mount -o subvolid=5 "$(part "$D0" 3)" "$top" || fail "mount old system"
mkdir -p "$top/@/home/tester"
echo "precious" > "$top/@/home/tester/MARKER"
chown -R 1000:1000 "$top/@/home/tester"
echo "$(cat "$top/@/.snapshots/1/snapshot/etc/os-release" 2>/dev/null | head -1)"
umount "$top"
