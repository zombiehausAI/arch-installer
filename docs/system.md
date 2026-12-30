# What you get

## Desktop

KDE Plasma, GNOME, COSMIC, Xfce, Cinnamon, MATE, LXQt, Budgie, Hyprland, or none (boots to a text
console login). Each gets the desktop, a terminal, a file manager and the network, sound
and Bluetooth bits, and nothing else: no office suite, mail client, games or software
store. NetworkManager and Bluetooth come with every desktop choice, and PipeWire is the
sound server on every install (ALSA, PulseAudio and JACK programs all use it). The package
lists are in `lib/desktop.sh`.

KDE Plasma is the exception on admin tools: it also gets System Settings, Info Center, the
System Monitor, System Log, Partition Manager, the firewall and disk-health modules, and
Okular, Kate, Ark, Gwenview, Spectacle and KCalc, with the Plasma login manager as its
display manager (the full list is in [packages](packages.md)).

### Hyprland

Hyprland (a tiling Wayland compositor) comes ready to use, set up in `lib/hyprland.sh`:

- **Login:** `greetd` with `tuigreet`, a text login screen that starts `start-hyprland`
  (no X server or Qt needed).
- **Config:** Hyprland 0.57 reads only `~/.config/hypr/hyprland.lua`. The installer copies
  the example config that ships with the installed Hyprland package (so it always matches
  that version), swaps the file manager to Thunar, and adds a few lines. It goes in your
  home (unless you already have one there, as with a kept home) and in `/etc/skel`.
- **Started with the session:** Waybar (a bar with workspaces, window title, clock, sound,
  network, battery and tray), `mako` notifications, the NetworkManager and Bluetooth tray
  applets, and the polkit agent.
- **Included:** `kitty`, Thunar, `hyprlauncher`, `hyprlock`, `hyprpicker`, screenshots
  with `grim` and `slurp`, clipboard with `wl-clipboard`, `pavucontrol`, brightness and
  media keys, the Hyprland and GTK desktop portals, Qt Wayland, Font Awesome and emoji fonts.
- **Keys** (Super is the main key): `Q` terminal, `R` launcher, `E` files, `C` close,
  `M` exit, `L` lock, `1`-`0` workspaces, `Print` screenshot to the clipboard
  (`Shift+Print` for a region). The rest are the upstream defaults.

## Applications

You are asked which to install (answers key `apps`; `none` installs none). The default is
`brave,vscodium,vlc,obs,discord,mumble,moonlight,sunshine,steam,wine,dxvk,game-libs,lug-helper,openrazer,polychromatic,vulkan-tools,btrbk,base-devel,git,python312` (with no desktop: `base-devel`, `git`, `btrbk` and `python312`).

| Group | Choices |
|---|---|
| Browser, editor, media | `brave` (installs `brave-bin` and `brave-origin-bin`; the only browser, and Brave Origin is the default browser of a new install), `vscodium`, `vlc`, `obs` (`obs-studio`, native) |
| Chat and streaming | `discord` and `mumble` (native), `moonlight` (`moonlight-qt`, client), `sunshine` (game streaming host, AUR; its ports, including the 47990 web UI, are opened in `ufw` at first boot and its user service is enabled for every login) |
| Games | `steam`, `wine` (with winetricks, mono and gecko), `game-libs` (OpenAL, SDL2/SDL3 and VA-API, with the 32-bit SDL3 and VA-API libraries Wine and Steam games load), `dxvk` (Direct3D 9/10/11 on Vulkan, with `vkd3d` for Direct3D 12 and the 32-bit Vulkan, GnuTLS, PulseAudio and PipeWire libraries it needs; `dxvk-bin` from the AUR), `lug-helper` (Star Citizen Linux Users Group helper), `lutris`, `gamescope`, `gamemode`, `mangohud`, `protontricks`, `protonup-qt`, `lact`, `vulkan-tools` |
| Razer devices | `openrazer` (driver, built with DKMS, and daemon; your user is added to the `openrazer` group), `polychromatic` (settings app, AUR) |
| Mail and downloads | `proton-mail` (Proton's desktop app, AUR), `nzbget` (Usenet downloader, [setup](#nzbget)); neither is installed by default |
| Graphics | `nvidia` ([experimental](#nvidia-experimental-testers-wanted), only for supported NVIDIA cards) |
| Input devices | `input-remapper` (change what keys, mouse and controller buttons do; AUR, not installed by default) |
| System | `btrbk`, `linux-lts`, `linux-zen` (both get GRUB entries and re-signing), `zram-generator`, `nftables` |
| Shell and tools | `zsh`, `tmux`, `neovim`, `btop`, `ripgrep`, `fastfetch` |
| Python | `python312`: Python 3.12 (`python3.12`) next to the system Python 3.14, for AI and ML projects that need it; `uv` comes with it |

`zram-generator` sets up compressed swap in RAM (half the RAM, at most 16 GB, used before the swap
partition) and turns `zswap` off, which would otherwise catch pages before they reach it.

`brave`, `vscodium`, `sunshine`, `lug-helper`, `protonup-qt`, `polychromatic`, `input-remapper`, `proton-mail` and `python312` come from the AUR and are built with
`paru`, one package at a time and each retried once, so one broken or flaky build (a network timeout inside a package's own checks, for example) only skips that package and prints the `paru -S` line to run later; the rest come from the repos, where a failed batch falls back to one package at a time for the same reason. Steam and gamemode turn on the `multilib` repo and
install the 32-bit Mesa and Vulkan drivers first. `lug-helper` brings `zenity` and `polkit`.

The answers file can add more with `extra_packages`, `extra_aur`, `extra_services` and a
`post_install` script (see [installing](installing.md)).

### Update check

`arch-check-updates` looks for waiting repo updates (`checkupdates`), AUR updates (`paru -Qua`),
a newer release of the helper commands (`arch-tools check`) and new
[Arch news](https://archlinux.org/news/): items posted since your last full system upgrade. **It only tells you; nothing is
installed**, because some Arch updates need manual steps from the news first. Run `arch-update`
or `arch-tools update` when you are ready.

- **When:** a systemd user timer runs it for every user, weekly unless you choose otherwise, with
  up to 10 minutes of random delay. A run missed while the machine was off happens at the next
  login. If a check fails (no network yet, say) it tries again 15 minutes later, up to four runs a
  day.
- **How often:** every day, week or month. Choose it on Arch Control's Settings screen (or never), or:

  ```bash
  arch-check-updates --every            # shows the current choice
  arch-check-updates --every daily      # or weekly, monthly, never
  ```

  The one setting covers the whole check: Arch and AUR packages, news and helper commands. It is
  yours alone (no `sudo`), and tool updates keep it. It is saved in
  `~/.config/systemd/user/arch-check-updates.timer.d/frequency.conf`; weekly needs no file. If
  the choice is not on the Settings screen, run `arch-tools update`.
- **What you see:** a desktop notification, only when something is waiting. With no desktop, or
  without `libnotify`, the result is only in the journal. Run `arch-check-updates` to see it now.
- **Past results:** `journalctl --user -u arch-check-updates`
- **Next run:** `systemctl --user list-timers arch-check-updates.timer`
- **Off for you:** `systemctl --user mask arch-check-updates.timer`, then
  `systemctl --user stop arch-check-updates.timer`. **On again:** `unmask`, then `start`.
- **Off for every user:** `sudo systemctl --global disable arch-check-updates.timer`. Updating the
  tools does not turn it back on.
- **A system installed before this check:** `arch-tools update` adds it, from your next login.
  If there is no pop-up, `sudo pacman -S --needed libnotify`.

### Arch Control

An optional graphical front end, asked about during an install with a desktop (answers key
`install_ui`, default no). It has eleven screens and a tray icon (Firewall, Devices, Disks, Services, Timers,
Portable drive, Logs and Settings are new in 2.0). Packages are installed, removed and
updated in the window, and so are apps, desktops and the helper commands themselves. No terminal is
needed.

- **Health:** runs `arch-doctor` and shows the result.
- **Updates:** the latest Arch news, and the waiting repo and AUR packages. **Update now** opens the Packages screen on
  **Upgradable**, with the whole upgrade marked, and nothing changes yet. **Upgrade now** there
  starts it: the log shows in the window, and afterwards you are back at the list, reloaded. It
  stops at the review first if AUR packages have to be built (read their files, then **Apply**) or
  something would be removed. Read the news on the Updates screen before you start. The mirror refresh and package
  cache cleaning of `arch-update` are not part of it.
  **Arch tools**, on the same screen, shows the installed version. **Update tools** does what
  `arch-tools update` does; **Settings** chooses between stable releases and test builds, as
  [`arch-channel`](#updating-the-helper-commands) does. Both show what will happen first, ask for
  your password, log in the window, and end with **Restart Arch Control**. Stable releases older
  than 2.0 have no channel choice: come back with `arch-channel development`.
- **Packages:** a package manager for the repositories and the AUR ([below](#package-screen)).
  Apps and desktops are under **Curated** there ([below](#curated-bundles-and-your-own)).

- **Firewall:** turns `ufw` on or off, opens and closes TCP and UDP ports (also to the local
  network only), and has switches for SSH, KDE Connect, Sunshine, Steam Remote Play, Windows file
  sharing and network discovery. If `firewalld` or `nftables` is running, it changes nothing.
  In a terminal: `arch-firewall`.
- **Devices:** for a plugged-in USB device, one press lets you use it without root, stops it
  waking the PC, or stops it sleeping. You can also add a rules file you were given and remove
  your own (a copy stays in `/var/lib/arch-installer/udev-removed`). In a terminal: `arch-udev`.
- **Disks:** adds, removes and replaces btrfs disks, and makes separate ones ([below](#disks-20)).
- **Logs:** shows the newest 1000 lines of the system's errors since startup, Arch Control's own
  messages, package and settings changes, portable drive builds or disk changes, to copy or save
  for a bug report. It only reads. A log can hold usernames, drive serial numbers and network
  details, so look through it before sharing.
- **Services:** lists the system's and your own services, with the unit file, state and last log
  lines of the one selected. Start, stop, restart, and whether it starts automatically. Stopping or
  restarting what can end your session or network (login screen, D-Bus, NetworkManager and the
  like) takes a second press. In a terminal: `arch-service`.
- **Timers:** runs a command on a schedule. Give it a name and a command (or choose a program),
  pick how often, **Preview** the files and the next run, then **Create**. Run it as yourself
  (only while you are logged in) or as root. Each timer can be run now, turned off and read with
  its log; only those made here can be removed. In a terminal: `arch-timer`.
- **AUR:** **Settings** can turn it off, after a warning (or `arch-settings aur off`). Arch Control,
  `arch-update`, `arch-apps` and the update notice then leave the AUR alone. AUR packages that
  are installed stay but get no updates, among them default apps such as Brave. `paru` in a
  terminal still works. The installer and portable drive builds are not affected.
- **Font:** the window follows your desktop's font and size. Under **Settings**, untick that to
  pick your own; the choice is in `~/.config/arch-control/font` and needs no password.
- **Portable drive:** makes or repairs a [portable drive](portable.md). It lists the disks with
  why one cannot be used, and asks for the last characters of the serial number before it
  erases anything.
- **Settings:** mirror country, number and order, **Refresh now** (the old list is kept if the
  new one is empty, and saved as `mirrorlist.bak`), weekly refresh, update checks, release
  channel, package cache, snapshots and 32-bit packages. **Clean now** keeps 3, 1 or no versions of each package, shows what that frees,
  and removes leftovers of interrupted downloads. The weekly cleanup keeps 3. In a terminal: `arch-settings`.
- **Start it:** "Arch Control" in the app menu, or `arch-ui`.
- **Tray icon:** there while the window is open, or while the [update check](#update-check)
  has found updates. Its menu opens Arch Control; **Update now** opens the Updates screen, whose
  **Update now** opens the upgradable list. It also checks again, or hides the
  notice until the next check. In Hyprland it needs a bar with a tray, and starts at login
  only after you add `arch-ui --tray` to `hyprland.lua`.
- **Password:** the app runs as your user; what needs root goes through `pkexec` and
  `arch-pkg`, which takes fixed requests only. Your desktop's polkit agent asks, and remembers
  for a few minutes (**Lock now** ends that). Turning the firewall off, adding a rules file and
  making a timer that runs as root ask every time. Your own services and timers need no password. A desktop without a polkit agent running cannot ask.
- **Asked once:** the installer asks. On a system that was never asked, `arch-tools update` asks
  (and so does `install-tools.sh`), if it has a desktop and you are at a terminal. A no is
  remembered in `/etc/arch-installer/no-ui` and it is not asked again.
- **Add it later:** `arch-tools --install-ui`, or `arch-tools update --install-ui` to update the
  tools too. This also works after a no. `arch-tools update` then keeps it current.
- **Remove it:** `sudo rm -r /usr/local/lib/arch-ui /usr/local/sbin/arch-pkg /usr/local/sbin/arch-pkg-ask /usr/local/sbin/arch-portable-helper /usr/share/polkit-1/actions/local.arch-control.pkg.policy /usr/share/polkit-1/actions/local.arch-control.ask.policy /usr/share/polkit-1/actions/local.arch-control.portable.policy /usr/local/share/icons/hicolor/scalable/apps/arch-control.svg /usr/local/bin/arch-ui /usr/local/share/applications/arch-ui.desktop /etc/xdg/autostart/arch-ui-tray.desktop`
- **Icon:** its own, a blue stone arch with a white keystone
  ([`arch-control.svg`](../ui/ArchUi/arch-control.svg)), installed in
  `/usr/local/share/icons`. It is not the Arch Linux logo: this is not an official Arch project.
- **What it is:** a .NET app with a [Photino](https://www.tryphotino.io/) window, drawn with
  `webkit2gtk-4.1`. It is self-contained (no .NET to install, about 80 MB on disk), a separate
  download in each release, and checked against its published SHA-256. x86_64 only.

### Package screen

A package manager in the style of Synaptic. pacman resolves the dependencies; the app shows what
it will do.

- **Table:** every package of your repositories, plus what you installed from the AUR, with
  installed and latest versions and size. Click a column to sort.
- **Sidebar:** all, installed, not installed, upgradable, installed by you, no longer needed,
  marked changes; by category (games, internet, office and so on, for desktop applications in the
  repositories, installed or not); or by origin (each repository enabled in `pacman.conf`, the AUR, and local).
- **Search:** filters the table as you type.
- **AUR:** listed like any repository, to browse, sort (by votes, say) and search. Its list (about
  16 MB) is fetched once a day, or on **Reload**, and loads after the repositories.
- **AUR categories:** the AUR has none, so one is taken from the official app of the same name
  (`-git`, `-bin` and the like set aside), else from the uploader's keywords. Many AUR packages
  have neither and appear in no category.
- **Deciding on an AUR package:** the description shows warnings (orphaned, flagged out of date,
  old, few votes, an install script that runs as root, downloads without checksums), maintainer,
  votes, popularity, dates, license, how it is made, where it downloads from, dependencies and
  conflicts, with buttons for its AUR page (comments) and website. **Build recipe** shows its files.
  The warnings are hints, not a security check: read the recipe.
- **Signing keys:** when a recipe checks its downloads with GPG, the review lists the keys, and
  **Apply** adds them to your keyring.
- **GPG hangs** ("waiting for lock") on a system installed with 1.7.0 or older: the installer could
  leave a stale lock. Remove it once:
  `gpgconf --kill all; rm -f ~/.gnupg/public-keys.d/{pubring.db.lock,.#lk*}`
- **Optional dependencies:** the review lists those of what you install, and, when removing, the
  installed ones that nothing else requires (noting who else lists them as optional). Nothing is
  ticked for you; **All** ticks the whole list.
- **Marking:** click the box on a row (or double-click, Space, or the right-click menu). Green is
  installed, orange has an upgrade, blue is marked to install or upgrade, red to remove.
  **Mark all upgrades** updates the whole system: Arch does not support upgrading one repository
  package alone.
- **Details** below the table: description, dependencies (with buttons to mark optional ones) and
  the installed files.
- **Reload** fetches the package databases again; **Apply…** shows the preview first.
- **Nothing changes until Apply.** The preview lists every package to be removed, installed or
  updated, with versions (old → new for upgrades) and download sizes. The one exception is
  **Upgrade now**, after **Update now** on the Updates screen: the table is the list, and the
  preview is only waited on for AUR builds and removals. Changing a mark brings back **Apply…**.
- **No partial upgrades.** Installing anything updates the whole system in the same run, so the
  latest Arch news is shown with the preview.
- **Removing** takes the dependencies nothing else needs (`pacman -Rns`). A dependency you
  installed yourself, or ticked as an optional extra, stays; find leftovers under "No longer
  needed". Critical packages (the kernel, bootloader, pacman, sudo, your desktop and login screen
  among them) are refused.
- **AUR:** anyone can publish there. Every build file is shown, including those of AUR
  dependencies, and Apply stays off until you tick that you read them. The build uses exactly those
  files, as your user; only installing the result is done as root. Tools installed only to build
  are removed afterwards.
- **Questions:** pacman runs without asking. Where it would ask to replace a conflicting package,
  it stops and changes nothing: do that one in a terminal. The same goes for AUR packages that need
  a signing key you have not imported, or a dependency the screen cannot work out.
- **Several at once:** Ctrl+click adds a row to the selection and Shift+click selects a range
  (Shift with the arrow keys too). Right-click marks them all; Space marks or unmarks them.
- **While the list reloads** a notice says so and the old rows are greyed out. A failed reload
  offers to try again.
- **While applying** the window cannot be closed and there is no cancel. The log is in the window,
  and pacman's part also in `/var/log/arch-pkg.log`.

### Curated bundles and your own

**Curated**, at the top of the package screen's sidebar, lists sets of packages. Each row says
whether it is installed, and selecting it shows what is in it.

- **Apps:** every application [`arch-apps`](packages.md) knows. Select one or more (Ctrl or
  Shift) and press **Install** or **Remove** ([removing apps](#removing-apps)). Installing shows
  the usual review (AUR recipes included), then sets the apps up (`arch-apps --setup`).
  Removing shows what `arch-apps --remove` would do before anything runs. `git` and
  `base-devel` are locked.
- **Desktops:** **Add** or **Remove** one at a time, with its own review
  ([`arch-desktop`](#adding-and-removing-desktops-later)). The one you are using cannot be
  removed from inside it.
- **My bundles:** your own sets. In the package table, select packages and press **Create
  bundle** (a new name) or **Add to bundle** (one you have); both are in the right-click menu
  too. **Create bundle** and **Add to bundle** under My bundles take you to the table to select
  them. Installing a bundle installs what is missing.
  - Each is a plain list in `~/.config/arch-control/bundles/`, one package a line (`aur:name`
    for the AUR). Copy a file to another PC to have it there (**Open folder**, then **Refresh**).
  - **Remove its packages** offers only what that bundle installed itself, and not what another
    bundle, an installed app or desktop, or a package that stays needs.
  - **Delete bundle** asks what to do with those: keep them, remove them, or mark them as
    dependencies, so that they show under "No longer needed".
  - **Import…** makes a bundle from a link (a gist, a GitHub repository or one of its files, a
    file on GitLab, or any other `https` text file), a pasted list, a file, or what you have
    installed here. One package a line; `aur:` is optional, as each name is looked up. Only
    package names are read, and you untick what you do not want before saving. Untick this PC's
    drivers before using an "installed here" bundle on another one.
  - **Share…** shows a bundle's text to copy, or saves it to a file.
  - The installer and the portable drive builder can start a new system with a bundle
    ([how](installing.md#a-bundle-of-your-own-20)).
  - **Check for changes** reads a linked bundle's source again and shows the difference;
    nothing changes until you take it.

### Updating the helper commands

The helper commands are copies made at install time. `arch-tools update` brings them (and the
lists `arch-apps` uses) to the latest release, and Arch Control with them if it is installed. A system installed before `arch-tools` existed
unpacks a release and runs `sudo bash arch-installer/lib/install-tools.sh` once. Neither
changes anything else: not the system, the boot setup or your files. The one addition beyond the
commands is the weekly update check timer above. `arch-tools` trusts the
release it downloads as much as you trusted the installer, and verifies it against the
published SHA-256.

**Release channel** (2.0): `arch-channel development` follows the test builds of the next
release, `arch-channel stable` goes back to releases, and `arch-channel` alone says which one you
are on. Switching installs that channel's newest commands and Arch Control at once, takes away
commands the other release does not have, and changes no packages or settings. `arch-tools update`
follows the channel. Arch Control has the same under **Settings**.

Every install with a desktop has `flatpak`, with **only** the Flathub remote and only for your
user (`flatpak remote-add --user`). There is no system-wide Flatpak remote and no software store;
always use `flatpak --user`. Arch's `flatpak` package ships a system-wide Flathub definition; the installer deletes it and adds a `NoExtract` line to `pacman.conf` so upgrades do not bring it back.

### Removing apps

`arch-apps --remove vlc,obs` (or **Remove unchecked** in Arch Control) uninstalls apps with
`pacman -Rns`: their packages, the dependencies nothing else needs, and their config files in
`/etc`. Before anything changes it lists every package that will go, what stays and why, and
warnings for the apps that need one, then asks. Files in your home folder are kept.

- **Stays installed:** a package another installed app uses, one that something else requires, and
  anything belonging to the base system or a desktop.
- **Also undone:** the app's services, Sunshine's firewall ports, the OBS virtual camera, zram
  settings (zswap is on again after a restart), the Brave default-browser file, and the GRUB entry
  of a removed kernel. Group memberships stay.
- **Refused:** `git` and `base-devel` (the AUR needs them), and the kernel that is running.
- **Remembered:** removed apps are listed in `/etc/arch-installer/removed-apps`, so `arch-apps`
  does not install them again. That covers `--remove`, Arch Control's Apps and Packages screens, and
  default apps you left out in the installer. `arch-apps --only vlc` (or ticking it in Arch Control)
  brings one back and takes it off the list. Uninstalling with `pacman` directly is not remembered,
  and a package that something else depends on is still installed with it. A default app that you
  never removed or left out, such as one a newer release adds, is installed by `arch-apps`.
  Leaving it unticked in Arch Control records nothing.

### Adding and removing desktops later

`arch-desktop list` shows which desktops are installed (`status` prints the same for scripts, without sudo). `arch-desktop add xfce` installs another
one (names: `kde gnome cosmic xfce cinnamon mate budgie lxqt hyprland`); `arch-desktop remove xfce`
removes it with the packages only it needed. The lists are the installer's own. Packages another
installed desktop uses (a shared login screen, file manager or terminal) stay, and so do
`virt-manager`, `flatpak` and the fonts. Your home folder and settings are never touched. A new
desktop shows up in the session menu of the login screen you already have; `--login` makes its
own login screen the one used from now on (the default only when there was none). Removing the
desktop that owns the login screen hands it to one that remains, or boots to a text console when
none is left. Do the removal from a text console (Ctrl+Alt+F3), not from the desktop itself.

### Using the tools on another Arch system

The helper commands do not need this installer. On any working Arch system: download the release
tar, unpack it, and run `sudo bash arch-installer/lib/install-tools.sh`. It refuses on anything
that is not Arch and changes nothing but the commands (and their lists) and the weekly update
check timer. `arch-doctor`,
`arch-update` and `arch-rollback` skip what the system lacks (snapper, paru, the installer's boot
setup). See the README.

## NZBGet

When chosen, NZBGet runs as your user from your next login (`systemctl --user start nzbget` starts
it at once). Open <http://localhost:6789>; the login is `nzbget` / `tegbzn6789`, its public default,
so change it under Settings, Security. The first start creates `~/.config/nzbget.conf`, which
listens on this PC only; downloads go to `~/downloads`. To reach it from other devices, change the
password first, then set `ControlIP=0.0.0.0` and run `sudo ufw allow 6789/tcp`. The package's own
system service is not used. An existing `~/.config/nzbget.conf` is left as it is.

## NVIDIA (experimental, testers wanted)

**Nobody has tested this on a real NVIDIA card yet.** The maintainer has none, and the VM tests
cannot cover it. If you try it, please [open an issue](https://github.com/zombiehausAI/arch-installer/issues)
whether it works or not.

- **Which cards:** GTX 16, RTX 20 and newer (Turing onwards). Older cards stay on `nouveau`; their
  drivers exist only in the AUR and are not offered.
- **What is installed:** `nvidia-open-dkms` (built for every installed kernel), `nvidia-utils`,
  `lib32-nvidia-utils` (Steam and Wine) and `libva-nvidia-driver` (video decoding).
- **Choosing it:** the installer asks when it finds a supported card. On an installed system,
  `arch-tools update`, then `arch-apps --only nvidia` and restart.
- **If the screen stays black:** switch to a text console (Ctrl+Alt+F3), or pick a snapshot in the
  boot menu, then `sudo arch-apps --remove nvidia` and restart to get `nouveau` back.
- **What to report:** the card (`lspci | grep -i -e vga -e 3d`), laptop or desktop, Secure Boot on
  or off, the output of `arch-doctor` and `dkms status`, and whether the desktop, suspend and
  resume, and a game work.

## Flatpak apps in a kept home

When a kept home holds user Flatpak apps and this install added the native version of the same
app (OBS, Moonlight, Sunshine, Discord, Mumble, VLC, Steam, Lutris, Brave, VSCodium, ProtonUp-Qt),
the installer writes `~/FLATPAK-CONFLICTS.txt` listing them. Both copies can start, but the
native apps read other settings folders than the Flatpak copies. The note explains how to remove
either copy. Nothing is deleted, and an existing note is never overwritten.

## Gaming setup

When any game application is chosen, matched to a working gaming install:

- `vm.max_map_count` raised to 16777216 (the kernel default 1048576 is too low for Star
  Citizen), in `/etc/sysctl.d/80-gaming.conf`.
- `uinput` loaded for Steam Input.
- Controller and VR udev rules (`steam-devices`).
- VKB joysticks: `/etc/udev/rules.d/50-vkb.rules` gives the logged-in user their `hidraw`
  devices, so Wine games see them. On an already installed system with Steam, Wine or Lutris,
  `arch-apps` adds it (run `arch-tools update` first to get a release that has it).
- `ntsync` loaded (`ntsync-autoload`).
- DXVK for Windows games under Wine: `dxvk-bin` is installed, but a Wine prefix only uses it
  after `setup_dxvk install` is run in that prefix (Steam and Proton bring their own DXVK).
- Your user in the `video`, `render` and `input` groups.

## Every install also gets

- **Packages:** `reflector`, `pacman-contrib`, `bluez-utils`, `pciutils`, `usbutils`,
  `man-pages`, `smartmontools`, `nvme-cli`, `lm_sensors`, `rsync`, `wget`, `unzip`, `zip`, `7zip`, `cabextract`,
  `bash-completion`, `openssh`, `ufw` and `ffmpeg`, plus the printing and virtualization packages below.
- **Filesystem tools:** to format, check and repair btrfs, ext2/3/4, XFS, F2FS, JFS, FAT32
  (`dosfstools`, `mtools`), exFAT (`exfatprogs`), NTFS (`ntfs-3g`, `ntfsprogs`) and UDF discs
  (`udftools`) (the last three are new in 2.0). On an older install:
  `sudo pacman -S mtools exfatprogs ntfs-3g ntfsprogs udftools`.
- **DKMS:** `dkms` and `linux-headers` (plus the headers for `linux-lts` or `linux-zen` when you
  choose them), so out-of-tree kernel modules such as `v4l2loopback-dkms` (OBS virtual camera)
  build on install and on every kernel update. With Secure Boot set up, DKMS signs the modules
  with the installer's own key, the one you enroll at the blue screen. Choosing `obs` also
  installs `v4l2loopback-dkms` and loads it at boot, for OBS's virtual camera.
- **Printing:** CUPS (started on demand by `cups.socket`) with `cups-filters`, Ghostscript and
  Gutenprint drivers. `avahi` and `nss-mdns` find network printers (the firewall allows
  5353/udp for it), and `ipp-usb` handles USB printers that speak IPP. Add printers in System
  Settings (Plasma, `print-manager`), `system-config-printer` (other desktops), or
  `http://localhost:631`. `brlaser` (AUR) is the driver for Brother laser printers such as the HL-2270DW, and `epson-inkjet-printer-escpr2` (AUR) for Epson ESC/P-R printers such as the M2170. `sane` and `sane-airscan` scan on network all-in-ones (the Epson M2170 scans driverless over eSCL). Other vendor drivers, such as `hplip`, are not included.
- **Services on by default:** NetworkManager, `sshd` (no root login over SSH), the `ufw`
  firewall (incoming denied, SSH allowed; the SSH rule is added by a one-time service at
  first boot because `ufw` cannot add rules inside a chroot), Bluetooth, weekly `fstrim`,
  time sync, weekly mirror refresh (`reflector`, for your timezone's country),
  `paccache` cleanup, a weekly update check (below) and monthly btrfs scrubs.
- **Virtualization (KVM):** `qemu-desktop`, `libvirt` (started at boot, with its default NAT
  network), UEFI firmware (`edk2-ovmf`), a TPM emulator (`swtpm`), `dnsmasq`, `dmidecode` and
  `virtiofsd`. Your user is in the `kvm` and `libvirt` groups, so `virsh` and VMs work
  without a password. With a desktop, `virt-manager` and `virt-viewer` are added too.
  The tools the VM test suite needs on the host are installed as well (`cdrtools`, `7zip`,
  `virt-firmware`, `python`, `shellcheck`); see [testing.md](testing.md).
- **Package manager:** pacman `Color`, `ParallelDownloads` and `VerbosePkgLists`;
  `makepkg` uses all cores, up to one build job per 2 GB of memory.
- **All firmware:** every `linux-firmware` part (including the server NIC ones),
  `sof-firmware`, `alsa-firmware`, `alsa-ucm-conf`, `wireless-regdb`, `fwupd`, both AMD and
  Intel microcode, and the three AUR firmware packages that silence mkinitcpio warnings.
- **Graphics:** Mesa with the AMD and Intel drivers. NVIDIA is not set up; install its
  driver yourself.
- **AUR ready:** `paru` is built from the AUR for your user during the install.

## Disks (2.0)

The **Disks** screen of Arch Control, or `arch-disks` in a terminal, manages btrfs. It does not
partition or shrink anything; use KDE Partition Manager or another tool for that.

- **Shows each disk**, its partitions and everything mounted from each, with the subvolume.
- **Shows every mounted btrfs filesystem** (room used and free, one copy or two, its disks, read
  errors, the last damage check) and its subvolumes, with the disks under each. A subvolume is not
  tied to particular disks: its files can be on any disk of the filesystem. Snapshots are counted,
  not listed.
- **Shows every other disk**, with what is on it or why it is left alone.
- **Adds a disk** to `/home`, to the system or to a storage disk, for more room. With **two
  copies** (mirroring), everything survives one disk failing, and the room is that of the smaller
  side. Without it, **count on losing everything on that filesystem if either disk fails**.
- **Removes a disk**, moving its files to the others first, or **replaces** one, a failing or
  missing one included.
- **Switches** between one copy and two.
- **Makes a separate disk** at `/mnt/NAME`, mounted at every start, or mounts a disk that already
  holds btrfs and keeps its files.
- **Checks for damage** (a btrfs scrub).

```
arch-disks                              # show
sudo arch-disks add /dev/sdb /home mirror
sudo arch-disks remove /dev/sdb /home
sudo arch-disks replace 2 /dev/sdc /home    # 2 is the disk's number in "show"
sudo arch-disks mirror /home on|off
sudo arch-disks storage /dev/sdb games      # ERASES it; mounted at /mnt/games
sudo arch-disks mount /dev/sdb backups      # keeps its files
sudo arch-disks scrub /home start|cancel
```

Before a change it shows the commands it will run, and goes ahead only when you type the last 4
characters of that disk's serial number (and `-3` for partition 3). `--dry-run` only shows.
In Arch Control the change needs your password every time, and keeps running if you close the
window; **Refresh** shows how far it is. It is not put to sleep halfway.

It will not write to a disk that is mounted or used as swap, is named in `fstab` or `crypttab`,
belongs to a btrfs filesystem on several disks, holds encryption, LVM, RAID or ZFS, has an EFI
partition (a system may boot from it), or reports no serial number. USB and removable disks
cannot be added to the system or `/home`. Anything else on a chosen disk **is erased**.

**If a disk of a two-copy filesystem dies,** btrfs does not mount it by itself. For a storage
disk or `/home`, mount it once with `mount -o degraded /dev/OTHER /mountpoint` (from a text
console if `/home` stops the start), then replace the missing disk. For the system, press `e` on
the boot menu entry, add `rootflags=degraded` to the `linux` line and start with Ctrl+X.

## Snapshots

Snapper with `snap-pac` takes a snapshot before and after each pacman run. `grub-btrfs`
adds the snapshots to the GRUB menu so you can boot into one. A separate btrfs `/home`
can get its own light snapper config (one daily and one weekly snapshot, only the newest of each
kept). It is opt-in (the `home_snapshots` question, default no), because a big game library in
`/home` makes snapshots costly.

## Network

NetworkManager runs on every install, with its own front end per desktop (Plasma's
`plasma-nm`, GNOME and COSMIC built in, `nm-applet` on the rest). With no desktop, `nmtui`
(a menu) and `nmcli` connect to Wi-Fi from the console, and a note in `/etc/motd` says how.
The Wi-Fi regulatory country is copied from the live session. The Wi-Fi and network
connections saved in the live session are copied to the new system (you are asked), after
any found on your old system.

## Console colors

Gentoo-style: a green `user@host` and blue path prompt (red host for root), colored `ls`,
`grep`, `diff` and `ip`, and colored man pages, for every user
(`/etc/profile.d/gentoo-colors.sh`).

## Helper commands

| Command | What it does |
|---|---|
| `arch-doctor` | Checks boot, Secure Boot signing, snapshots, services, network and the gaming setup |
| `arch-tools` | `--install-ui` adds [Arch Control](#arch-control). `arch-tools check` compares the installed tools with the latest GitHub release; `arch-tools update` downloads it, checks its SHA-256 and replaces only the helper commands, their lists and the update check units. `--file TARBALL` updates from a release you already downloaded |
| `arch-apps` | Installs the default applications you are missing, from the lists of your release, or your [own defaults](customizing.md) (`--list` only shows them, `--only a,b` installs just those, `--status` lists every app and whether it is installed, `--remember a,b` records apps as removed, `--remove a,b` [uninstalls them](#removing-apps)). For a newer release's defaults, run `arch-tools update` first. It updates the system first |
| `arch-desktop` | `list`, `add NAME` and `remove NAME` for desktop environments (see above); `--login` and `--yes` options |
| `arch-check-updates` | Says whether repo, AUR or helper command updates are waiting, and installs nothing. A timer runs it weekly for each user, or daily or monthly with `--every` (at the next login if the machine was off) and shows a desktop notification. Turn it off with `systemctl --user mask arch-check-updates.timer` |
| `arch-update` | Shows Arch news, refreshes mirrors, runs `paru -Syu`, cleans the package cache |
| `arch-rollback` | A snapper rollback of `/` plus a rebuilt boot menu |
| `arch-sign-boot` | Rebuilds and signs GRUB and the kernel (run by a pacman hook) |
| `arch-remove-old` | Deletes the kept old system and leftovers (see [backup](backup-and-restore.md)) |
| `arch-channel` | 2.0. `stable` or `development` ([release channel](#updating-the-helper-commands)) |
| `arch-firewall` | 2.0. `show`, `on`, `off`, `open PORT tcp\|udp\|both [lan]`, `close RULE`, `service NAME on\|off` (`ssh kdeconnect sunshine steam samba mdns`) |
| `arch-disks` | 2.0. btrfs disks ([below](#disks-20)) |
| `arch-udev` | 2.0. `show`, `add access\|nowake\|nosleep VENDOR:PRODUCT`, `remove NAME.rules` |
| `arch-settings` | 2.0. `show`, `mirrors set COUNTRY\|all COUNT rate\|age`, `mirrors refresh`, `cache clean [3\|1\|0]`, `snapshots on\|off NUMBER HOURLY DAILY`, `multilib on\|off`, and `weekly on\|off` for `mirrors` and `cache` |
| `arch-service` | 2.0. `list --system` or `--user`; `show`, `start`, `stop`, `restart`, `enable`, `disable`, each with `--system\|--user NAME.service` |
| `arch-timer` | 2.0. Runs a command on a schedule (below) |
| `arch-portable` | 2.0. `list`, `build`, `repair` ([portable drive](portable.md)) |
| `arch-installer` | On a portable drive only: the installer it carries |

Commands that change the system ask for `sudo` themselves. `arch-timer` takes the command to run
as base64, so that quotes and new lines arrive as written:

```bash
arch-timer create --user notes calendar:daily yes "$(echo 'date >> ~/notes.txt' | base64 -w0)"
arch-timer run --user arch-timer-notes.timer
arch-timer remove --user arch-timer-notes.timer
```

`WHEN` is `calendar:` with any [`OnCalendar`](https://man.archlinux.org/man/systemd.time.7)
expression, or `boot:MINUTES`; `yes` runs a missed one when the PC is next on. `preview` with the
same arguments shows the files and the next run without creating anything. A `--user` timer runs
only while you are logged in; a `--system` one runs as root.

## Locale and timezone

The timezone is asked: your old system's, else the live session's, else America/Chicago.
Locale and keymap (en_US, us) are set in `lib/common.sh`. The hardware clock is kept in
**local time** (`hwclock --systohc --localtime`, so `/etc/adjtime` says `LOCAL`), the way
Windows keeps it, so a dual-boot machine does not shift its time. systemd prints a warning
about a local-time RTC; it works. Hibernation is not set up.
