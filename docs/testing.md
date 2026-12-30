# Testing

The installer formats disks, so it is tested in a KVM virtual machine that sees only disk
image files. **Never run the installer, or any disk command, against a real machine's disks
to test it.**

## Step by step

This takes you from a fresh clone to a passing test. The VM sees only disk image files under
`~/vm-tests`, so your real disks are never touched. Run everything as your normal user, not
with `sudo`.

**1. Check the machine.** You need an x86_64 Linux with virtualization turned on in the
firmware (Intel VT-x or AMD-V), at least 6 GB of free memory for each VM, about 20 GB of free
disk and an internet connection (the VM downloads packages as a real install does).

```bash
ls -l /dev/kvm        # must exist, and be writable by you
```

If it exists but you cannot write to it, add yourself to the `kvm` group
(`sudo usermod -aG kvm "$USER"`), then log out and back in.

**2. Install the tools.** On Arch (a system from this installer already has them):

```bash
sudo pacman -S --needed git qemu-desktop edk2-ovmf swtpm cdrtools 7zip virt-firmware python
```

On openSUSE: `sudo zypper install git qemu-x86 qemu-img qemu-ovmf-x86_64 swtpm virt-firmware
mkisofs 7zip python3`.

**3. Get the code.** Clone your fork, or this repository:

```bash
git clone https://github.com/zombiehausAI/arch-installer.git
cd arch-installer
```

**4. Download the Fedora live ISO** (about 3 GB) and check it:

```bash
mkdir -p ~/vm-tests/images
(
    cd ~/vm-tests/images
    base=https://download.fedoraproject.org/pub/fedora/linux/releases/45/Workstation/x86_64/iso
    curl -fLO "$base/Fedora-Workstation-Live-45-1.4.x86_64.iso"
    curl -fLO "$base/Fedora-Workstation-45-1.4-x86_64-CHECKSUM"
    sha256sum -c --ignore-missing Fedora-Workstation-45-1.4-x86_64-CHECKSUM
)
```

It must print `OK`. A warning about improperly formatted lines is normal. The file name is
fixed in `tests/run.sh` and `tests/vm.py`; for a newer Fedora, change it there.

Only the `live-arch` and `live-debian` scenarios need other live images. Save them in the same
folder as `archlinux-x86_64.iso` (from [archlinux.org](https://archlinux.org/download/)) and
`debian-live-standard.iso` (the "standard" image from
[Debian](https://www.debian.org/CD/live/)), and check them against the published checksums.

**5. Download the old system image** (about 300 MB). Only the `tumbleweed-*` scenarios and
`explore` use it. It is saved under the short name the tests expect:

```bash
(
    cd ~/vm-tests/images
    base=https://download.opensuse.org/tumbleweed/appliances
    name=openSUSE-Tumbleweed-Minimal-VM.x86_64-kvm-and-xen.qcow2
    curl -fLO "$base/$name"
    curl -fsSL "$base/$name.sha256" | sha256sum -c && mv "$name" tumbleweed.qcow2
)
```

It must print `OK`. Tumbleweed is a rolling release, so you get the current image.

**6. Run one small scenario** from the repository folder. It installs a console system on a
blank disk, boots it and checks it:

```bash
tests/run.sh blank-small
```

The screen fills with the VM's console. No typing is needed. The end must read:

```
--- blank-small: PASS
All scenarios passed.
```

`blank-small` and `tumbleweed-keep` together took about 7 minutes on the owner's machine.

**7. Run more.** Name any scenarios from the list below, or none to run all of them one after
another, which takes far longer:

```bash
tests/run.sh tumbleweed-keep secure-boot
tests/run.sh
```

**8. If one fails,** look for the first `FAIL` line in its logs:

```bash
grep -m5 FAIL ~/vm-tests/work/blank-small.log         # the install
grep -m5 FAIL ~/vm-tests/work/blank-small-boot.log    # the installed system, after booting
```

A failed scenario keeps its disk images (see [Cleaning up](#cleaning-up)).

## Installing from a portable drive

The same scenarios can run from a [portable drive](portable.md) in place of the Fedora live ISO,
to test the installer it carries:

```bash
tests/run.sh --from-portable              # every scenario that applies
tests/run.sh --from-portable blank-small
PORTABLE_BASE=keep tests/run.sh --from-portable blank-small   # reuse the drive made last time
```

It first makes a drive from your working copy (the `portable-base` scenario, which still needs
the Fedora ISO). Each scenario then boots a throw-away copy of that drive from USB, runs the
drive's `arch-installer`, and boots the result as usual. On top of the scenario's own checks, the
drive must never be offered as a target, keep its partitions and stay marked portable.

`live-arch`, `live-debian` and `bootstrap` are skipped: they test other live systems. Work files
and logs are in `~/vm-tests/work-portable`. A reused drive carries the installer as it was when
it was made, and once Arch ships a newer kernel the installer asks for a restart and stops, so
reuse it only for a while.

## Testing your fork

The tests run your working copy, including `defaults.conf`, so you do not need to commit or
publish first. After editing [`defaults.conf`](../defaults.conf):

```bash
tests/run.sh own-defaults
```

That installs KDE Plasma with your default apps and extra packages, checks that every one of
their packages is there (a failed AUR build fails the test) and boots the result. It needs
about 14 GB of disk and takes longer than the small scenarios. It does not check
`default_apps_console`, `extra_services`, `arch-apps` on your lists or `update_repo`.

Your `extra_packages` are also installed by the other scenarios, unless their `answers.conf`
sets its own. `full-defaults` names the owner's apps itself, so it does not test yours.

## The VM suite

`tests/run.sh [scenario ...]` boots a live ISO (Fedora, unless the scenario names another) under KVM with UEFI firmware (OVMF),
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

The tools in step 2 and the images in steps 4 and 5. Set `VMDIR` to use another folder than
`~/vm-tests`. `vm.py` looks for the UEFI firmware in `/usr/share/qemu` (openSUSE) and
`/usr/share/edk2` (Arch, Fedora). Disk images, ISOs and logs stay in that folder, outside the
repository.

### Scenarios

A scenario is a folder under `tests/scenarios/`:

| File | Meaning |
|---|---|
| `disks` | One line per disk: a size like `40G`, or `tumbleweed` for a copy of the old image |
| `answers.conf` | The installer answers (`@D0@`, `@D1@` stand for the disks) |
| `live` | Optional; the live system to boot, `arch` or `debian` (attached as a USB disk) |
| `setup.sh` | Optional; runs in the live VM first (builds the old system, markers) |
| `run.sh` | Optional; starts the installer itself (`wizard` answers it as the `--gui` window would). Use `$INSTALLER`, not a path, so `--from-portable` works |
| `not-from-portable` | Optional; its presence skips the scenario with `--from-portable` |
| `verify.sh` | Checks run in the live VM after the install |
| `boot` | Optional; its presence boots the installed system and adds scenario-specific checks |
| `boot2` | Optional; restarts that system and runs these checks (`disks`: it still starts after its disks changed) |

Current scenarios:

- `own-defaults`: KDE Plasma with what `defaults.conf` says; see above.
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

- `portable`: builds a drive on a USB disk with an internal disk beside it, which must stay byte
  for byte unchanged, as must the firmware entries; then boots the drive alone on fresh firmware.
- `portable-repair`: builds a drive, repairs it twice (the second time deleting old copies), and
  checks that `/home` and the computer name survive; then boots it.
- `wizard`: a scratch install through `--ask-window`, with a script answering each question as
  the `--gui` window would, with one press of Back; then boots. The window itself is not started.
- `disks`: installs on one disk, then runs `arch-disks` on the booted system against three spare
  ones (refusals, add, mirror, replace, remove, a storage disk, scrub), restarts it with the
  system mirrored on two disks, and checks it again.

Also in `tests/scenarios/`: the `desktop-*`, `live-*` and `bootstrap` scenarios, `blank-large`, `ext4-home`, `home-two-drives`, `home-two-drives-swapped`,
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
    lib/arch-doctor.sh lib/arch-update.sh lib/arch-rollback.sh lib/arch-apps.sh lib/arch-desktop.sh lib/arch-tools.sh lib/arch-channel.sh lib/arch-check-updates.sh lib/install-tools.sh lib/install-ui.sh lib/arch-pkg.sh lib/arch-pkg-ask.sh lib/arch-settings.sh lib/arch-firewall.sh lib/arch-disks.sh lib/arch-udev.sh lib/remove-apps.sh lib/nvidia.sh lib/apps.sh lib/defaults.sh lib/tuning.sh \
    lib/hyprland.sh lib/live.sh lib/portable-grub.sh lib/arch-portable.sh lib/arch-portable-helper.sh lib/arch-timer.sh lib/arch-service.sh tests/run.sh tests/clean.sh
```

These also run in GitHub Actions on every push.
