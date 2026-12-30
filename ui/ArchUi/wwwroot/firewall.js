"use strict";
// The Firewall and Devices pages. Also what the pages that change the system share.

// The page whose change is running: nothing else can be pressed or opened until it answers.
let working_on = "";

function change(page, command, extra) {
    working_on = page;
    $(page).inert = true;
    $(`${page}-status`).textContent = "Working...";
    send(command, extra);
}

function answered(page, error) {
    if (working_on === page) working_on = "";
    $(page).inert = false;
    if (error) $("error").textContent = error;
}

// For what cannot be taken back lightly: the first press says so, the second does it.
function sure(button, warning, run) {
    const text = button.textContent;
    let armed = false;
    button.addEventListener("click", () => {
        if (!armed) {
            armed = true;
            button.textContent = warning;
            return;
        }
        armed = false;
        button.textContent = text;
        run();
    });
    button.addEventListener("blur", () => { armed = false; button.textContent = text; });
    return button;
}

function button(text, run) {
    const made = element("button", text);
    made.type = "button";
    if (run) made.addEventListener("click", run);
    return made;
}

function box(text, on, changed) {
    const label = element("label");
    const tick = element("input");
    tick.type = "checkbox";
    tick.checked = on;
    tick.addEventListener("change", () => changed(tick));
    label.append(tick, element("span", ` ${text}`));
    return label;
}

// --- Firewall

const SERVICE_NAMES = {
    ssh: "SSH: log in to this PC from another", kdeconnect: "KDE Connect: your phone (local network)",
    sunshine: "Sunshine: stream games from this PC", steam: "Steam Remote Play (local network)",
    samba: "Windows file sharing (local network)", mdns: "Find printers and devices on the network",
};
const PROTOCOLS = { tcp: "TCP", udp: "UDP", both: "TCP and UDP" };
let firewallOn = false;
let sshWarned = false;

const firewallDo = (...args) => change("firewall", "firewallset", { args });

// One row for a port: "local network only" is three rules underneath.
function portRows(rules) {
    const rows = new Map();
    for (const rule of rules) {
        const key = rule.port ? [rule.action, rule.port, rule.proto, rule.scope].join("|") : rule.text;
        if (!rows.has(key)) rows.set(key, { ...rule, texts: [] });
        rows.get(key).texts.push(rule.text);
    }
    return [...rows.values()];
}

function portText(r) {
    if (!r.port) return r.text;
    const from = r.scope === "any" ? "" : r.scope === "lan" ? " · local network only" : ` · from ${r.scope}`;
    return `${r.port} ${PROTOCOLS[r.proto]}${from}${r.action === "allow" ? "" : ` · ${r.action}`}`;
}

function drawFirewall(result) {
    firewallOn = result.state === "on";
    const usable = result.state === "on" || result.state === "off";
    $("firewall-body").hidden = !usable;
    $("firewall-status").textContent = {
        on: "On: other computers reach only what is open below.",
        off: "Off: every port that something listens on can be reached.",
        missing: "ufw is not installed, so there is nothing to manage here.",
        other: `${result.other} is running, so this page changes nothing.`,
    }[result.state] ?? "The firewall could not be read.";
    if (!usable) return;
    const power = button(firewallOn ? "Turn the firewall off" : "Turn the firewall on");
    if (firewallOn) sure(power, "Press again to turn it off", () => firewallDo("off"));
    else power.addEventListener("click", () => firewallDo("on"));
    $("firewall-power").replaceChildren(power);

    $("services").replaceChildren(...result.services.map(s => row("", box(SERVICE_NAMES[s.name] ?? s.name, s.on, tick => {
        if (!tick.checked && s.name === "ssh" && !sshWarned) {
            sshWarned = true;
            tick.checked = true;
            $("error").textContent = "If you are connected by SSH, closing it ends your access. Untick it again to close it.";
            return;
        }
        firewallDo("service", s.name, onOff(tick));
    }))));

    const rows = portRows(result.rules);
    $("ports").replaceChildren(...rows.length
        ? rows.map(r => row("", element("span", portText(r), "grow"), button("Close", () => firewallDo("close", ...r.texts))))
        : [row("", element("span", "Nothing is open.", "dim"))]);
}

$("firewall-refresh").addEventListener("click", () => change("firewall", "firewall"));
$("port-open").addEventListener("click", () => {
    const port = $("port").value.trim().replace("-", ":");
    if (!/^\d{1,5}(:\d{1,5})?$/.test(port)) {
        $("error").textContent = "A port is a number, such as 8080, or a range such as 8000-8010.";
        return;
    }
    firewallDo("open", port, $("protocol").value, ...($("lan").checked ? ["lan"] : []));
});

// --- Devices

const deviceDo = (...args) => change("devices", "deviceset", { args });

function drawDevices(result) {
    $("devices-status").textContent = "Rules for what you plug in. Those that come with packages are not listed or changed.";
    $("device-list").replaceChildren(...result.devices.map(d => row("",
        element("span", d.name || "Unnamed device", "grow"), element("span", d.id, "dim"),
        button("Use without root", () => deviceDo("add", "access", d.id)),
        button("Never wake the PC", () => deviceDo("add", "nowake", d.id)),
        button("Never sleep", () => deviceDo("add", "nosleep", d.id)))));
    $("rule-list").replaceChildren(...result.rules.length
        ? result.rules.map(r => row("", element("span", r.file, "name"), element("span", r.note, "grow dim"),
            button("View", () => send("rulefile", { name: r.file })),
            sure(button("Remove"), "Press again to remove", () => deviceDo("remove", r.file))))
        : [row("", element("span", "You have no rules of your own.", "dim"))]);
}

$("rule-file").addEventListener("change", () => {
    const file = $("rule-file").files[0];
    if (!file) return;
    if (file.size > 30000) {
        $("error").textContent = "That is too large for a rules file.";
        return;
    }
    file.text().then(text => {
        $("rule-name").value = file.name;
        $("rule-text").value = text;
    });
});
$("rule-add").addEventListener("click", () => {
    const name = $("rule-name").value.trim();
    const term = $("rule-text").value;
    if (!name.endsWith(".rules") || !term.trim()) {
        $("error").textContent = "Give a name ending in .rules, and the rule.";
        return;
    }
    change("devices", "devicerule", { name, term: `${term.trimEnd()}\n` });
});

Object.assign(screens, {
    firewall(result) {
        answered("firewall", result.error);
        drawFirewall(result);
    },
    devices(result) {
        answered("devices", result.error);
        drawDevices(result);
        if (!result.error) {
            $("rule-name").value = "";
            $("rule-text").value = "";
        }
    },
    rulefile(result) {
        $("rule-view").hidden = false;
        $("rule-view").textContent = `${result.name}\n\n${result.text}`;
    },
});

// Nothing else can be opened while a change is running.
document.querySelector("nav").addEventListener("click", e => { if (working_on) e.stopPropagation(); }, true);
