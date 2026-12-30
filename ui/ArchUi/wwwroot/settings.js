"use strict";
// The Settings page, and the "Unlocked" note beside the tabs.

let channel = "";
let values = {};

const set = (...args) => change("settings", "set", { args });
const onOff = tick => tick.checked ? "on" : "off";

// Sizes come in points, as the desktop states them.
function applyFont(font) {
    const root = document.documentElement.style;
    const px = font ? font.size * 4 / 3 : 13;
    root.setProperty("--font", font ? `"${font.family.replace(/["\\]/g, "")}"` : "system-ui");
    root.setProperty("--size", `${px}px`);
    ROW = Math.max(24, Math.round(px * 1.85));
    root.setProperty("--row", `${ROW}px`);
    if (byName.size) draw();
}

function drawFont(result) {
    applyFont(result.font);
    $("font-follow").checked = result.follow;
    $("font-desktop").textContent = result.desktop ? `(${result.desktop.family}, ${result.desktop.size})` : "";
    const families = [...result.families];
    if (result.font && !families.includes(result.font.family)) families.unshift(result.font.family);
    $("font-family").replaceChildren(...families.map(name => {
        const option = element("option", name);
        option.value = name;
        return option;
    }));
    $("font-family").value = result.font?.family ?? families[0] ?? "";
    $("font-size").value = result.font?.size ?? 10;
    $("font-family").disabled = result.follow;
    $("font-size").disabled = result.follow;
}

const saveFont = () => send("fontsave", { args: [$("font-family").value, String($("font-size").value)] });

// Before the button is pressed: what the choice would free.
function drawFree() {
    const free = values[`cache.free${$("cache-keep").value}`];
    $("cache-free").textContent = !free ? "" : free === "nothing" ? "Nothing to remove." : `Frees ${free}.`;
}

function drawSettings(result) {
    const before = values.aur;
    values = result.values ?? {};
    // The lists that include AUR packages are read again.
    if (before && values.aur && before !== values.aur) {
        loaded.delete("updates");
        if (byName.size) loadCatalog(false);
    }
    const has = key => key in values;
    $("settings-status").textContent = result.message ?? (result.values ? "Changes apply at once and ask for your password." : "");
    $("every-row").hidden = !result.every;
    if (result.every) $("every").value = result.every;
    channel = result.channel ?? "";
    $("channel-row").hidden = !channel;
    if (channel) $("channel").value = channel;

    $("mirrors").hidden = !has("mirrors.country");
    if (has("mirrors.country")) {
        $("country").replaceChildren(...[{ code: "all", name: "Everywhere" }, ...result.countries].map(c => {
            const option = element("option", c.name);
            option.value = c.code;
            return option;
        }));
        $("country").value = values["mirrors.country"];
        $("mirror-count").value = values["mirrors.count"];
        $("mirror-sort").value = values["mirrors.sort"];
        $("mirrors-weekly").checked = values["mirrors.weekly"] === "on";
        $("servers").replaceChildren(...result.servers.map(s => row("", element("span", s, "dim"))));
    }
    $("aur").hidden = !has("aur");
    $("aur-on").checked = values.aur === "on";
    const names = values["aur.installed"] ?? "";
    $("aur-warning").hidden = true;
    $("aur-note").textContent = values.aur === "on" ? ""
        : "Off: nothing installed from the AUR is updated unless you turn it back on." + (names ? ` Not updated: ${names}` : "");
    $("aur-packages").textContent = names ? `Installed from outside the repositories: ${names}` : "Nothing from the AUR is installed now.";
    $("cache").hidden = !has("cache.weekly");
    $("cache-size").textContent = `Downloaded packages take ${values["cache.size"] ?? "?"}.`;
    if (!$("cache-keep").value) $("cache-keep").value = "3";
    drawFree();
    $("cache-weekly").checked = values["cache.weekly"] === "on";
    $("snapshots").hidden = !has("snapshots.hourly");
    $("snap-hourly").checked = values["snapshots.hourly"] === "on";
    $("snap-number").value = values["snapshots.number"];
    $("snap-hours").value = values["snapshots.keephourly"];
    $("snap-days").value = values["snapshots.keepdaily"];
    $("multilib").hidden = !has("multilib");
    $("multilib-on").checked = values.multilib === "on";
}

$("every").addEventListener("change", () => send("every", { every: $("every").value }));
$("channel").addEventListener("change", () => {
    const wanted = $("channel").value;
    // It shows what is installed until the switch is done.
    $("channel").value = channel;
    if (wanted !== channel) openTask("channel", { tools: wanted });
});
$("mirrors-save").addEventListener("click", () => set("mirrors", "set", $("country").value, $("mirror-count").value, $("mirror-sort").value));
$("mirrors-refresh").addEventListener("click", () => set("mirrors", "refresh"));
$("mirrors-weekly").addEventListener("change", () => set("mirrors", "weekly", onOff($("mirrors-weekly"))));
$("cache-keep").addEventListener("change", drawFree);
$("cache-clean").addEventListener("click", () => set("cache", "clean", $("cache-keep").value));
$("cache-weekly").addEventListener("change", () => set("cache", "weekly", onOff($("cache-weekly"))));
$("snap-save").addEventListener("click", () =>
    set("snapshots", onOff($("snap-hourly")), $("snap-number").value, $("snap-hours").value, $("snap-days").value));
// Turning it off waits until the warning is accepted.
$("aur-on").addEventListener("change", () => {
    if ($("aur-on").checked) {
        $("aur-warning").hidden = true;
        if (values.aur === "off") set("aur", "on");
    } else {
        $("aur-warning").hidden = false;
    }
});
$("aur-confirm").addEventListener("click", () => set("aur", "off"));
$("aur-keep").addEventListener("click", () => {
    $("aur-on").checked = true;
    $("aur-warning").hidden = true;
});
$("multilib-on").addEventListener("change", () => set("multilib", onOff($("multilib-on"))));
$("lock").addEventListener("click", () => send("lock"));
// Unticking keeps what is shown, as the user's own.
$("font-follow").addEventListener("change", () => $("font-follow").checked ? send("fontsave", { args: [] }) : saveFont());
$("font-family").addEventListener("change", saveFont);
$("font-size").addEventListener("change", saveFont);

Object.assign(screens, {
    settings(result) {
        answered("settings", result.error);
        drawSettings(result);
    },
    font: drawFont,
    lockstate(result) {
        $("unlocked").hidden = !result.unlocked;
    },
});

// polkit forgets after a few minutes. Asked past send(), which would clear the error line.
const lockState = () => window.external.sendMessage(JSON.stringify({ command: "lockstate" }));
setInterval(lockState, 15000);
lockState();
// Read again when the window is come back to: the desktop's font may have changed.
const readFont = () => window.external.sendMessage(JSON.stringify({ command: "font" }));
window.addEventListener("focus", readFont);
readFont();
