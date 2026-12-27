#!/usr/bin/env bash
# Installed as arch-check-updates and run weekly by a systemd user timer. Says whether repo, AUR
# or helper command updates are waiting, on the terminal and as a desktop notification. It only
# looks: nothing is installed, and checkupdates leaves the pacman database alone.
# What is waiting is saved for the tray icon of Arch Control, which is started if installed.
# Exit 1 means a check or the notification failed, and the service tries again later.
set -euo pipefail

failed=no lines=()
# count COMMAND...: sets n to the number of lines it prints. checkupdates exits 2, and paru 1,
# when there is nothing to update.
count() {
    local out status=0 none=$1
    shift
    out=$("$@" 2>/dev/null) || status=$?
    n=0
    if [[ -n $out ]]; then n=$(wc -l <<< "$out"); fi
    ((status == 0 || status == none))
}

if command -v checkupdates >/dev/null; then
    if ! count 2 checkupdates; then failed=yes; elif ((n)); then lines+=("$n package update(s): run arch-update"); fi
fi
if command -v paru >/dev/null; then
    if ! count 1 paru -Qua; then failed=yes; elif ((n)); then lines+=("$n AUR update(s): run arch-update"); fi
fi
if command -v arch-tools >/dev/null; then
    if ! out=$(arch-tools check 2>/dev/null); then
        failed=yes
    elif [[ $out == *"Update available"* ]]; then
        lines+=("Newer helper commands: run arch-tools update")
    fi
fi

state=${XDG_STATE_HOME:-$HOME/.local/state}/arch-updates/pending
if ((${#lines[@]})); then
    printf '%s\n' "${lines[@]}"
    mkdir -p "${state%/*}"
    printf '%s\n' "${lines[@]}" > "$state.new"
    mv "$state.new" "$state"
    # Its own unit: a child of the check's service would be stopped with it. It does nothing
    # if the icon is already there.
    if [[ -x /usr/local/lib/arch-ui/arch-ui ]] && command -v systemd-run >/dev/null; then
        systemd-run --user --collect --quiet /usr/local/lib/arch-ui/arch-ui --tray \
            || echo "Warning: the tray icon was not started." >&2
    fi
    if [[ -n ${WAYLAND_DISPLAY:-}${DISPLAY:-}${DBUS_SESSION_BUS_ADDRESS:-} ]] && command -v notify-send >/dev/null; then
        notify-send --app-name="Arch updates" --icon=system-software-update --urgency=normal \
            "Updates are waiting" "$(printf '%s\n' "${lines[@]}")" || failed=yes
    fi
elif [[ $failed == no ]]; then
    # Only a check that worked may say that nothing is waiting.
    rm -f "$state"
    echo "Everything is up to date."
fi
[[ $failed == no ]] || { echo "Not every check worked (no network?)." >&2; exit 1; }
