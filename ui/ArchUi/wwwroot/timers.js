"use strict";
// The Timers page: make a command run on a schedule, and see what already does.

let allTimers = [];
let pickedTimer = null; // "scope name"
let previewed = null; // the form as it was when previewed: only that is created

function schedule() {
    const when = $("t-when").value;
    const time = $("t-time").value || "00:00";
    if (when === "hourly") return "calendar:hourly";
    if (when === "daily") return `calendar:*-*-* ${time}`;
    if (when === "weekly") return `calendar:${$("t-day").value} *-*-* ${time}`;
    if (when === "monthly") return `calendar:*-*-01 ${time}`;
    if (when === "boot") return `boot:${$("t-minutes").value}`;
    return `calendar:${$("t-custom").value.trim()}`;
}

const newTimer = () => ({
    args: [$("t-scope").value, $("t-name").value.trim(), schedule(), $("t-persist").checked ? "yes" : "no"],
    term: $("t-command").value,
});

function showFields() {
    const when = $("t-when").value;
    $("t-day-row").hidden = when !== "weekly";
    $("t-time-row").hidden = !["daily", "weekly", "monthly"].includes(when);
    $("t-minutes-row").hidden = when !== "boot";
    $("t-custom-row").hidden = when !== "custom";
    $("t-persist-row").hidden = when === "boot";
}

// Any change asks for a new preview before anything is made.
function changed() {
    previewed = null;
    $("t-create").disabled = true;
    $("t-preview").hidden = true;
    showFields();
}

for (const id of ["t-name", "t-scope", "t-command", "t-when", "t-day", "t-time", "t-minutes", "t-custom", "t-persist"]) {
    $(id).addEventListener("input", changed);
    $(id).addEventListener("change", changed);
}
showFields();

$("t-file").addEventListener("click", () => send("timerfile"));
$("t-show").addEventListener("click", () => {
    const made = newTimer();
    if (!/^[a-z0-9][a-z0-9-]*$/.test(made.args[1])) {
        $("error").textContent = "Give a name of small letters, numbers and -.";
        return;
    }
    if (!made.term.trim()) {
        $("error").textContent = "Give the command to run.";
        return;
    }
    previewed = JSON.stringify(made);
    send("timerpreview", made);
});
$("t-create").addEventListener("click", () => {
    if (previewed !== JSON.stringify(newTimer())) return changed();
    change("timers", "timercreate", newTimer());
});

function timerButton(timer, action, text) {
    return button(text, () => change("timers", "timerset", { args: [action, timer.scope, timer.name] }));
}

function timerActions(t) {
    const made = [timerButton(t, "run", "Run now"),
        t.enabled === "disabled" || t.state !== "active" ? timerButton(t, "enable", "Turn on") : timerButton(t, "disable", "Turn off")];
    if (t.made) {
        made.push(sure(button("Remove"), "Press again to remove",
            () => change("timers", "timerset", { args: ["remove", t.scope, t.name] })));
    }
    return made;
}

function pickTimer(t) {
    pickedTimer = `${t.scope} ${t.name}`;
    drawTimers();
    send("timershow", { args: [t.scope, t.name] });
}

function drawTimers() {
    const scope = $("timer-scope").value;
    // Those made here first: they are what people come back for.
    const shown = allTimers.filter(t => t.scope === scope).sort((a, b) => b.made - a.made);
    $("timer-list").replaceChildren(...shown.length ? shown.map(t => {
        const item = row("", element("span", t.name.replace(/\.timer$/, "").replace(/^arch-timer-/, ""), "name"),
            element("span", t.made ? "yours" : "", "dim"),
            element("span", t.state === "active" ? `next: ${t.next || "after startup"}` : "off", "grow dim"),
            element("span", t.last ? `last: ${t.last}` : "", "dim"));
        item.title = t.name;
        item.tabIndex = 0;
        if (`${t.scope} ${t.name}` === pickedTimer) item.classList.add("selected");
        item.addEventListener("click", () => pickTimer(t));
        item.addEventListener("keydown", e => { if (e.key === "Enter") pickTimer(t); });
        return item;
    }) : [row("", element("span", "No timers.", "dim"))]);

    const picked = shown.find(t => `${t.scope} ${t.name}` === pickedTimer);
    $("timer-picked").textContent = picked ? picked.name : "Select a timer.";
    $("timer-actions").replaceChildren(...picked ? timerActions(picked) : []);
    if (!picked) $("timer-text").hidden = true;
}

$("timers-refresh").addEventListener("click", () => change("timers", "timers"));
$("timer-scope").addEventListener("change", drawTimers);

Object.assign(screens, {
    timers(result) {
        answered("timers", result.error);
        allTimers = result.timers;
        $("timers-status").textContent = "Your own timers need no password. Making one that runs as root asks every time.";
        drawTimers();
    },
    timerfile(result) {
        // Quoted, so that a path with spaces stays one word.
        $("t-command").value = `'${result.path.replaceAll("'", "'\\''")}'`;
        changed();
    },
    timerpreview(result) {
        if (previewed === null) return;
        if (result.error) {
            $("error").textContent = result.error;
            return;
        }
        $("t-preview").hidden = false;
        $("t-preview").textContent = result.text;
        $("t-create").disabled = false;
    },
    timermade(result) {
        answered("timers", result.error);
        if (!result.error) {
            $("timer-scope").value = $("t-scope").value;
            $("t-name").value = "";
            $("t-command").value = "";
            changed();
        }
        send("timers");
        if (result.error) $("error").textContent = result.error;
    },
});
