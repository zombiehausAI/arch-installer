"use strict";

const $ = id => document.getElementById(id);
const labels = { ok: "OK", fail: "FAIL", note: "Note" };
const loaded = new Set(["doctor", "packages"]);
const chosen = new Set();
const unwanted = new Set();
let waiting = 0;

function send(command, extra = {}) {
    $("error").textContent = "";
    window.external.sendMessage(JSON.stringify({ command, ...extra }));
}

// Text from the system goes in with textContent only, never as HTML.
function element(tag, text, className) {
    const node = document.createElement(tag);
    if (text) node.textContent = text;
    if (className) node.className = className;
    return node;
}

function row(className, ...children) {
    const item = element("li", "", className);
    item.append(...children);
    return item;
}

function ask(command) {
    if (command === "doctor") {
        $("run").disabled = true;
        $("doctor-status").textContent = "Checking...";
    } else {
        $({ updates: "recheck", apps: "reload", desktops: "redesktops" }[command]).disabled = true;
        $(`${command}-status`).textContent = "Looking...";
    }
    send(command);
    if (command === "updates") send("every");
}

const screens = {
    doctor(result) {
        $("run").disabled = false;
        $("run").textContent = "Run again";
        $("report").replaceChildren();
        for (const section of result.sections) {
            const list = element("ul");
            for (const check of section.checks) {
                list.append(row(check.status, element("span", labels[check.status], "mark"), element("span", check.text)));
            }
            $("report").append(element("h2", section.name), list);
        }
        const failed = result.sections.flatMap(s => s.checks).filter(c => c.status === "fail").length;
        $("doctor-status").textContent = result.error
            ?? (failed ? `${failed} check(s) failed.` : "All checks passed.");
    },

    updates(result) {
        $("recheck").disabled = false;
        const count = result.packages.length;
        waiting = count;
        $("update").disabled = count === 0 && !result.newTools;
        const summary = [count ? `${count} package update(s) waiting.` : "No package updates found."];
        if (result.newTools) summary.push("Newer helper commands are available.");
        $("updates-status").textContent = [...summary, ...result.errors].join(" ");
        $("news").replaceChildren(...result.news.map(item => {
            const title = element("a", item.title, "grow");
            title.tabIndex = 0;
            title.addEventListener("click", () => send("news", { link: item.link }));
            title.addEventListener("keydown", e => { if (e.key === "Enter") title.click(); });
            return row("", element("span", item.date, "dim"), title);
        }));
        $("packages").replaceChildren(...result.packages.map(p => row("",
            element("span", p.name, "grow"), element("span", `${p.from} → ${p.to}`, "dim"), element("span", p.source, "dim"))));
    },

    // How often the background check runs; hidden where the helper cannot say.
    every(result) {
        $("every-row").hidden = !result.every;
        if (result.every) $("every").value = result.every;
    },

    apps(result) {
        $("reload").disabled = false;
        chosen.clear();
        unwanted.clear();
        $("install").disabled = true;
        $("remove").disabled = true;
        const missing = result.apps.filter(a => !a.installed).length;
        $("apps-status").textContent = result.error
            ?? `${result.apps.length - missing} installed, ${missing} not installed. Tick to install, untick to remove.`;
        const rows = result.apps.map(app => {
            const box = element("input");
            box.type = "checkbox";
            box.checked = app.installed;
            box.disabled = app.installed && app.locked;
            box.addEventListener("change", () => {
                // Only a change from how things are now counts.
                const set = app.installed ? unwanted : chosen;
                if (box.checked !== app.installed) set.add(app.name); else set.delete(app.name);
                $("install").disabled = chosen.size === 0;
                $("remove").disabled = unwanted.size === 0;
            });
            const label = element("label");
            const state = [
                app.installed ? "installed" : "",
                app.default ? "default" : "",
                app.removed && !app.installed ? "removed by you" : "",
                app.installed && app.locked ? "required" : "",
            ].filter(Boolean).join(", ");
            label.append(box, element("span", app.name, "grow"), element("span", state, "dim"));
            return [app.category, row("", label)];
        });
        // One heading for each category, installed or not.
        const categories = [...new Set(result.apps.map(a => a.category))].sort();
        $("list").replaceChildren(...categories.flatMap(category => [
            element("li", category, "category"),
            ...rows.filter(([c]) => c === category).map(([, item]) => item),
        ]));
    },

    desktops(result) {
        $("redesktops").disabled = false;
        $("desktops-status").textContent = result.error
            ?? "Adding updates the system first. Removing keeps your files and settings. You are asked before anything changes.";
        $("desktop-list").replaceChildren(...result.desktops.map(desktop => {
            const state = [desktop.installed ? "installed" : "", desktop.current ? "in use" : ""].filter(Boolean).join(", ");
            const button = element("button", desktop.installed ? "Remove" : "Add");
            button.type = "button";
            button.disabled = desktop.installed && desktop.current;
            button.addEventListener("click", () => openTask("desktops", { desktop: desktop.name }));
            return row("", element("span", desktop.name, "grow"), element("span", state, "dim"), button);
        }));
    },

    // The tray asks for a screen.
    show(result) {
        if (result.screen !== "updates") return;
        // Looked up again: what is on the screen may be old.
        loaded.delete("updates");
        document.querySelector('nav button[data-screen="updates"]').click();
    },

    error(result) {
        $("error").textContent = result.error;
    },
};

for (const tab of document.querySelectorAll("nav button")) {
    tab.addEventListener("click", () => {
        const name = tab.dataset.screen;
        for (const other of document.querySelectorAll("nav button")) other.removeAttribute("aria-current");
        tab.setAttribute("aria-current", "page");
        document.body.classList.toggle("wide", name === "packages");
        for (const section of document.querySelectorAll("section")) section.hidden = section.id !== (name === "packages" ? "packages-screen" : name);
        if (!loaded.has(name)) {
            loaded.add(name);
            ask(name);
        }
    });
}
$("run").addEventListener("click", () => ask("doctor"));
$("recheck").addEventListener("click", () => ask("updates"));
$("every").addEventListener("change", () => send("every", { every: $("every").value }));
$("reload").addEventListener("click", () => ask("apps"));
$("redesktops").addEventListener("click", () => ask("desktops"));
// Packages are updated in the window; newer helper commands alone still take a terminal.
$("update").addEventListener("click", () => waiting ? upgradeAll() : send("update"));
$("install").addEventListener("click", () => send("apppackages", { apps: [...chosen] }));
$("remove").addEventListener("click", () => openTask("apps", { apps: [...unwanted] }));
window.external.receiveMessage(message => {
    const { kind, data } = JSON.parse(message);
    screens[kind](data);
});
