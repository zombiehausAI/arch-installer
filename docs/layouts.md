# Layouts and what is kept

## The three choices

When a `/home` or an existing Linux system is found, you pick one of three:

- **Keep the current layout:** nothing is formatted. The old system moves to `@old-*`
  on its partition and a fresh system is created next to your home. Moving into `@old-*`
  needs a btrfs system partition, so this is offered only for btrfs. A system on ext4,
  XFS or another filesystem cannot be kept in place: it is listed, and you can reformat it
  or start from scratch, with the option to save it as a tar first
  (see [backup and restore](backup-and-restore.md)).
- **Reformat everything except /home:** EFI, swap and system are formatted. The old system
  is erased, unless you save a tar of it first. Needs a separate home to keep.
- **Start from scratch:** a disk is erased (any Linux system on it can be saved as a tar
  first) and laid out as below.

If a btrfs Linux system is found but no home can be kept (for example `/home` is inside the
system partition), keeping the layout moves the whole old system, with its `/home`, to
`@old-*` and makes a new `@home`.

## What can be kept

| Existing layout | What happens |
|---|---|
| Separate btrfs home | Home is not formatted. The system partition is. |
| btrfs `/home` on the system partition | Not formatted. The old system moves to `@old-*`. |
| Separate ext2/3/4, XFS, F2FS or JFS `/home` | Home is not formatted. The system partition is. |

Not supported: `/home` as a plain folder on a non-btrfs system partition (the system
partition is reformatted as btrfs), other filesystems, LVM, RAID and encrypted drives.
A home that spans several drives, including whole drives without a partition table, is
recognized and never touched.

When you reformat, the EFI partition is formatted unless it holds Windows boot files, and
the swap partition is recreated (both keep their IDs). When you keep the current layout
nothing is formatted.

## The layout from scratch

- Disks over 400 GB: EFI 488M, swap 61035M, system btrfs 244140M, home btrfs on the rest
  (a second disk can be added to `/home`).
- Smaller disks: EFI 1G, swap 8G, one btrfs for system and home.
- System subvolumes as openSUSE lays them out: `@`, with `@/var` (no copy-on-write),
  `@/usr/local`, `@/srv`, `@/root`, `@/opt` and `@/.snapshots`. The default subvolume is
  `@/.snapshots/1/snapshot`, so snapshots and rollbacks work like on openSUSE.
- Home is the `@home` subvolume for new installs; existing `@home`, `home`, `@/home` and
  separate partitions are recognized.

## How things are found

Devices are found by content (`blkid`, subvolume names, partition type), never by device
name, because `nvme0` and `nvme1` can swap between boots. The discovery code mounts
everything read-only and never formats, wipes or partitions any device of a home that is
being kept.

## Windows

Dual booting beside Windows (resizing its partition) is not supported. An EFI partition
that holds Windows boot files is not formatted.
