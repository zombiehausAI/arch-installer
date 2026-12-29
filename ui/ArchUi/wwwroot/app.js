"use strict";

const $ = id => document.getElementById(id);
const labels = { ok: "OK", fail: "FAIL", note: "Note" };
const loaded = new Set(["doctor", "packages"]);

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
        $("recheck").disabled = true;
        $(`${command}-status`).textContent = "Looking...";
    }
    send(command);
    if (command === "updates") send("every");
}

let channel = "";

function drawTools(tools) {
    $("tools").hidden = !tools?.installed;
    if (!tools?.installed) return;
    channel = tools.channel;
    $("tools-status").textContent = !tools.latest ? `Version ${tools.installed}. The newest release could not be checked.`
        : tools.newer ? `Version ${tools.installed} is installed; ${tools.latest} is available.`
            : `Version ${tools.installed}, up to date.`;
    $("tools-update").disabled = !tools.newer;
    $("channel-row").hidden = !channel;
    if (channel) $("channel").value = channel;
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
        $("update").disabled = count === 0;
        drawTools(result.tools);
        const summary = [count ? `${count} package update(s) waiting.` : "No package updates found."];
        if (result.newTools) summary.push("Newer Arch tools are available.");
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
$("update").addEventListener("click", () => upgradeAll());
$("tools-update").addEventListener("click", () => openTask("tools", { tools: "update" }));
$("channel").addEventListener("change", () => {
    const wanted = $("channel").value;
    // It shows what is installed until the switch is done.
    $("channel").value = channel;
    if (wanted !== channel) openTask("tools", { tools: wanted });
});
window.external.receiveMessage(message => {
    const { kind, data } = JSON.parse(message);
    screens[kind](data);
});
