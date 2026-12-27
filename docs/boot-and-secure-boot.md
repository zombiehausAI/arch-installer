# Boot and Secure Boot

## Boot loader and splash

GRUB with a quiet kernel command line and a hidden menu (press Esc during boot to show it).
Plymouth (`bgrt` theme) is added to the initramfs through a drop-in in
`/etc/mkinitcpio.conf.d/`. UEFI only.

## Secure Boot

Arch has no boot loader that firmware trusts, so the installer boots it through **shim**,
the same way openSUSE and Fedora do, with GRUB and the kernel signed by a key made during
the install. Secure Boot can stay on, and no firmware reset is needed.

- **shim:** if any EFI partition already has one (for example openSUSE's), it is reused.
  Otherwise Fedora's signed shim is downloaded: the latest with `dnf` on a Fedora live USB,
  and on other live systems one fixed build, checked against its checksum. It is copied before
  anything is formatted.
- **First boot:** shim starts a blue key screen once. Choose *Enroll MOK*, *Continue*,
  *Yes*, type **your account password** (US keyboard), then *Reboot*. Arch starts after that.
- **Updates:** a pacman hook (`arch-sign-boot`) rebuilds and re-signs GRUB and the kernel
  whenever `linux`, `linux-lts`, `linux-zen` or `grub` is upgraded. The key is in
  `/etc/secure-boot`; back it up.
- **How the GRUB image is built:** `grub-mkstandalone` makes a signed image with a fixed
  module list. Its embedded config does not change `prefix` (loading modules from disk is
  prohibited under Secure Boot); it finds the root filesystem and hands over to
  `/boot/grub/grub.cfg`.
- **Revoked shims:** Microsoft's 2011 signing CA expired in June 2026 and some older shims
  were then revoked. A shim that already boots on this computer works; one copied from
  elsewhere may not. If shim will not start, enable "Microsoft 3rd party UEFI CA" in the
  firmware setup (some Secured-core PCs ship with it off).
- **Not signed:** the initramfs and `grub.cfg` are not checked by shim, the same as on
  other distributions.
- If Secure Boot is off you are asked whether to set it up for later. A TPM is not needed:
  it only matters for disk encryption, which is not supported.

## Status

Both a plain install and a Secure Boot install are booted by the VM tests
([results](test-results.md)). In the Secure Boot test the firmware enforces Secure Boot and
boots shim, then the signed GRUB image, then the signed kernel. The signing key is put in
shim's key list directly, so the blue enrollment screen itself has not been driven by a test.
