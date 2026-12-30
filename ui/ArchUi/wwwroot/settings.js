"use strict";
// The Settings page, and the "Unlocked" note beside the tabs.

let channel = "";
let values = {};

const set = (...args) => change("settings", "set", { args });
const onOff = tick => tick.checked ? "on" : "off";

function drawSettings(result) {
    values = result.values ?? {};
    const has = key => key in values;
    $("settings-status").textContent = result.values ? "Changes apply at once and ask for your password." : "";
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
    $("cache").hidden = !has("cache.weekly");
    $("cache-size").textContent = `Downloaded packages take ${values["cache.size"] ?? "?"}.`;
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
$("cache-clean").addEventListener("click", () => set("cache", "clean"));
$("cache-weekly").addEventListener("change", () => set("cache", "weekly", onOff($("cache-weekly"))));
$("snap-save").addEventListener("click", () =>
    set("snapshots", onOff($("snap-hourly")), $("snap-number").value, $("snap-hours").value, $("snap-days").value));
$("multilib-on").addEventListener("change", () => set("multilib", onOff($("multilib-on"))));
$("lock").addEventListener("click", () => send("lock"));

Object.assign(screens, {
    settings(result) {
        answered("settings", result.error);
        drawSettings(result);
    },
    lockstate(result) {
        $("unlocked").hidden = !result.unlocked;
    },
});

// polkit forgets after a few minutes. Asked past send(), which would clear the error line.
const lockState = () => window.external.sendMessage(JSON.stringify({ command: "lockstate" }));
setInterval(lockState, 15000);
lockState();
