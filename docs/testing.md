# Testing

The installer formats disks, so it is tested in a KVM virtual machine that sees only disk
image files. **Never run the installer, or any disk command, against a real machine's disks
to test it.**

## The VM suite

`tests/run.sh [scenario ...]` boots the Fedora live ISO under KVM with UEFI firmware (OVMF),
drives it over the serial console, runs the installer unattended on blank or prepared disk
images, checks the result, then powers off, boots the **installed Arch** from the same
disks and runs checks inside it (services, firewall, snapshots, `arch-doctor`).

| File | Role |
|---|---|
| `tests/run.sh` | Entry point: checks the host, builds a payload ISO of the repo, runs each scenario |
| `tests/vm.py` | Starts QEMU and drives the serial console (stdlib Python only) |
| `tests/drive.py` | Makes a scenario's disk images, runs `inside.sh`, then boots the installed system |
| `tests/inside.sh` | Runs inside the live VM: scenario setup, the installer, the checks |
| `tests/scenarios/helpers.sh` | Shared checks and mount helpers |
| `tests/scenarios/boot-common.sh` | Checks run inside the installed system after it boots |
| `tests/scenarios/<name>/` | One scenario (below) |

### Host needs

`qemu-system-x86_64`, `qemu-img`, OVMF firmware, `mkisofs`, `7z`, `virt-fw-vars`, `python3`, a usable
`/dev/kvm`, and in `~/vm-tests/images` (override the folder with `VMDIR`):

- `Fedora-Workstation-Live-45-1.4.x86_64.iso` (check it against Fedora's published SHA-256)
- `tumbleweed.qcow2`, the openSUSE Tumbleweed minimal VM image, used as an old system: an
  EFI partition and one btrfs partition in the openSUSE layout with `@/home` and a snapshot
  as the default subvolume

On openSUSE: `zypper install qemu-x86 qemu-img qemu-ovmf-x86_64 swtpm virt-firmware`.
On Arch installed by this installer, all of it is already there (`qemu-desktop`, `edk2-ovmf`, `swtpm`,
`cdrtools`, `7zip`, `virt-firmware`, `python`); only the two images below are yours to download. `vm.py`
looks for the firmware in `/usr/share/qemu` (openSUSE) and `/usr/share/edk2` (Arch, Fedora). The Arch
paths have not been run on a real Arch install yet.
Disk images, ISOs and logs live in `~/vm-tests`, outside the repository, and are ignored by
git.

### Scenarios

A scenario is a folder under `tests/scenarios/`:

| File | Meaning |
|---|---|
| `disks` | One line per disk: a size like `40G`, or `tumbleweed` for a copy of the old image |
| `answers.conf` | The installer answers (`@D0@`, `@D1@` stand for the disks) |
| `setup.sh` | Optional; runs in the live VM first (builds the old system, markers) |
| `verify.sh` | Checks run in the live VM after the install |
| `boot` | Optional; its presence boots the installed system and adds scenario-specific checks |

Current scenarios:

- `blank-small`: scratch install on a blank 40 GB disk, then boot the result.
- `tumbleweed-keep`: keep-layout install next to Tumbleweed, with a marker file in the kept
  `@/home` that must survive; the old system must be set aside as `@old-*`; then boot.
- `secure-boot`: installs with the shim plan, checks shim and the signing, then boots with
  Secure Boot enforced (the key is put in shim's list through the firmware variables).
- `tumbleweed-restore`: the same install, then a second run that restores Tumbleweed (no boot
  step: the restored system has no known login).
- `hyprland`: scratch install with the Hyprland desktop; checks the greetd login, the Lua
  config in the user's home and `/etc/skel`, and `Hyprland --verify-config` after booting.
  The VM has no display, so a graphical session is not exercised.

Also in `tests/scenarios/`: `blank-large`, `ext4-home`, `home-two-drives`, `home-two-drives-swapped`,
`keep-separate`, `tar-backup`, `failed-rerun` and `full-defaults` (see [results](test-results.md)).

### Cleaning up

A scenario that passes deletes its own disk images, firmware variables and sockets, so a
full run leaves only small logs. A scenario that fails keeps its disks so you can look at
them (`VM_DISK=<image> VM_CMD='...' tests/run.sh explore`). Set `KEEP_DISKS=1` to keep
everything. `tests/clean.sh` removes what is left (`--logs` also removes logs and the extracted
kernel, `--images` also removes the downloaded ISO and Tumbleweed image). Scenarios need
about 5 GB of disk each, and 14 GB for `full-defaults`; running several at once multiplies that.

### Looking around

`VM_CMD='lsblk' tests/run.sh explore` runs one command in a VM (with the Tumbleweed disk
attached) instead of the installer.

## What the tests have found

Running the suite caught real installer bugs before any hardware did, for example
`/boot/grub` missing when `grub-mkconfig` first ran, and `ufw` being unable to add rules
inside a chroot.

## Static checks

```bash
for f in arch-install.sh lib/*.sh; do bash -n "$f"; done
shellcheck -x arch-install.sh lib/remove-old.sh lib/restore-tar.sh lib/sign-boot.sh \
    lib/arch-doctor.sh lib/arch-update.sh lib/arch-rollback.sh lib/arch-apps.sh lib/arch-desktop.sh lib/arch-tools.sh lib/install-tools.sh
```

These also run in GitHub Actions on every push.
