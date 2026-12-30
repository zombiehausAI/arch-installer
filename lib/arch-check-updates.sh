#!/usr/bin/env bash
# Installed as arch-check-updates and run by a systemd user timer, weekly unless changed. Says whether repo, AUR
# or helper command updates or unread Arch news are waiting, on the terminal and as a desktop
# notification. It only
# looks: nothing is installed, and checkupdates leaves the pacman database alone.
# What is waiting is saved for the tray icon of Arch Control, which is started if installed.
# Exit 1 means a check or the notification failed, and the service tries again later.
#   arch-check-updates                               check now
#   arch-check-updates --every [daily|weekly|monthly|never]   show or set how often the timer runs
set -euo pipefail

if [[ ${1:-} == --every ]]; then
    units=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user
    dropin=$units/arch-check-updates.timer.d/frequency.conf
    # "never" is the timer masked for this user.
    mask=$units/arch-check-updates.timer
    case ${2:-} in
        "")
            every=$(sed -n 's/^OnCalendar=\(..*\)$/\1/p' "$dropin" 2>/dev/null) || every=""
            if [[ $(readlink "$mask") == /dev/null ]]; then every=never; fi
            echo "${every:-weekly}"
            exit 0 ;;
        daily | weekly | monthly | never) ;;
        *) echo "Use: arch-check-updates --every daily|weekly|monthly|never" >&2; exit 2 ;;
    esac
    [[ $EUID -ne 0 ]] || { echo "Run this as your normal user, without sudo." >&2; exit 2; }
    if [[ $2 == never ]]; then
        mkdir -p "$units"
        ln -sfn /dev/null "$mask"
        if ! { systemctl --user daemon-reload && systemctl --user stop arch-check-updates.timer; }; then
            echo "Saved; it applies from your next login." >&2
        fi
        echo "Automatic checks are off."
        exit 0
    fi
    if [[ $(readlink "$mask") == /dev/null ]]; then
        rm -f "$mask"
        systemctl --user daemon-reload && systemctl --user start arch-check-updates.timer || true
    fi
    # The empty line drops the timer's own schedule. Weekly is that schedule, so no file.
    if [[ $2 == weekly ]]; then
        rm -f "$dropin"
    else
        mkdir -p "${dropin%/*}"
        printf '[Timer]\nOnCalendar=\nOnCalendar=%s\n' "$2" > "$dropin"
    fi
    if ! { systemctl --user daemon-reload && systemctl --user try-restart arch-check-updates.timer; }; then
        echo "Saved; it applies from your next login." >&2
    fi
    echo "Checking $2."
    exit 0
fi
(($# == 0)) || { echo "Use: arch-check-updates [--every daily|weekly|monthly|never]" >&2; exit 2; }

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

# Sets titles to the news posted since the last full system upgrade (before the first one:
# since the system was installed), however that upgrade was run.
new_news() {
    local log=${PACMAN_LOG:-/var/log/pacman.log} feed stamp since item title date
    titles=()
    feed=$(curl -fsS --max-time 15 https://archlinux.org/feeds/news/ 2>/dev/null) || return 1
    [[ $feed == *"<rss"* ]] || return 1
    stamp=$(grep -a 'starting full system upgrade' "$log" 2>/dev/null | tail -n 1) || stamp=$(head -n 1 "$log" 2>/dev/null) || stamp=""
    stamp=${stamp#\[}
    since=$(date -d "${stamp%%]*}" +%s 2>/dev/null) && [[ -n $stamp ]] || since=$(date -d '14 days ago' +%s)
    while IFS= read -r item; do
        [[ $item == *"<item>"* ]] || continue
        item=${item#*<item>}
        title=${item#*<title>} title=${title%%</title>*}
        date=${item#*<pubDate>} date=${date%%</pubDate>*}
        date=$(date -d "$date" +%s 2>/dev/null) || return 1
        if ((date > since)); then
            titles+=("$(sed 's/&lt;/</g; s/&gt;/>/g; s/&quot;/"/g; s/&#39;/'"'"'/g; s/&amp;/\&/g' <<< "$title")")
        fi
    done < <(tr '\n' ' ' <<< "$feed" | sed 's|</item>|\n|g')
}

if command -v checkupdates >/dev/null; then
    if ! count 2 checkupdates; then failed=yes; elif ((n)); then lines+=("$n package update(s): run arch-update"); fi
else
    lines+=("Arch updates are not checked: sudo pacman -S pacman-contrib")
fi
if command -v paru >/dev/null && [[ ! -e /etc/arch-installer/no-aur ]]; then
    if ! count 1 paru -Qua; then failed=yes; elif ((n)); then lines+=("$n AUR update(s): run arch-update"); fi
fi
if command -v arch-tools >/dev/null; then
    if ! out=$(arch-tools check 2>/dev/null); then
        failed=yes
    elif [[ $out == *"Update available"* ]]; then
        lines+=("Newer helper commands: run arch-tools update")
    fi
fi

news=0
if ! new_news; then
    failed=yes
elif ((${#titles[@]})); then
    news=1
    list=$(printf '; %s' "${titles[@]:0:3}")
    if ((${#titles[@]} > 3)); then list+="; and $((${#titles[@]} - 3)) more"; fi
    lines+=("${#titles[@]} new Arch news item(s): ${list:2}")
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
    heading="Updates are waiting"
    if ((news == ${#lines[@]})); then heading="New Arch news"; fi
    if [[ -n ${WAYLAND_DISPLAY:-}${DISPLAY:-}${DBUS_SESSION_BUS_ADDRESS:-} ]] && command -v notify-send >/dev/null; then
        notify-send --app-name="Arch updates" --icon=system-software-update --urgency=normal \
            "$heading" "$(printf '%s\n' "${lines[@]}")" || failed=yes
    fi
elif [[ $failed == no ]]; then
    # Only a check that worked may say that nothing is waiting.
    rm -f "$state"
    echo "Everything is up to date."
fi
[[ $failed == no ]] || { echo "Not every check worked (no network?)." >&2; exit 1; }
