"use strict";
// The installer's questions, one screen each, with what it said about them. The last screen is
// the plan, to approve.

const $ = id => document.getElementById(id);
const lines = [];
let context = []; // said since the last answer
let asked = null; // the question that waits
let collect = null; // gives the answer on screen, or null when there is none to send
let rewinding = false;
let installing = false;
let drawing = false;

function send(command, extra = {}) {
    window.external.sendMessage(JSON.stringify({ command, ...extra }));
}

// Text from the system goes in with textContent only, never as HTML.
function element(tag, text, className) {
    const node = document.createElement(tag);
    if (text) node.textContent = text;
    if (className) node.className = className;
    return node;
}

function input(type, value = "") {
    const made = element("input");
    made.type = type;
    made.value = value;
    return made;
}

// What makes a text answer wrong before it is sent; the installer checks what it needs itself.
const CHECKS = {
    username: [/^[a-z_][a-z0-9_-]*$/, "A username starts with a lowercase letter and has no spaces."],
    hostname: [/^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$/i, "A computer name is letters, numbers and -."],
};

// The sidebar's names; a question not listed here goes by its own words.
const NAMES = {
    portable: "Portable drive", secure_boot: "Secure Boot", keep_home: "Keep home", layout: "Layout",
    system: "Old system", disk: "Disk", extra_disk: "Second disk", efi: "EFI partition", swap: "Swap",
    username: "Username", password: "Password", hostname: "Computer name", timezone: "Time zone",
    copy_network: "Network settings", desktop: "Desktop", apps: "Applications", nvidia: "NVIDIA driver",
    install_ui: "Arch Control", home_snapshots: "Home snapshots", bundle: "Bundle", bundle_aur: "Bundle AUR",
    backup: "Backup", backup_folder: "Backup folder", install_tools: "Missing tools",
    portable_serial: "Confirm drive", remove_old: "Old copies", restore: "Restore", restore_which: "Which system",
    rollback_home: "Roll back home", confirm: "Confirm",
};

// The answered steps, each a way back to it, then the one on screen.
function drawSteps(steps, current) {
    const rows = steps.map(step => {
        const row = element("li");
        const go = element("button");
        go.type = "button";
        go.title = `${step.prompt}: ${step.answer}`;
        go.append(element("span", NAMES[step.key] ?? step.prompt), element("span", step.answer || "none", "dim"));
        go.addEventListener("click", () => back(String(step.at)));
        row.append(go);
        return row;
    });
    if (current) {
        const row = element("li", current);
        row.setAttribute("aria-current", "step");
        rows.push(row);
    }
    $("steps").firstElementChild.replaceChildren(...rows);
    $("steps").scrollTop = $("steps").scrollHeight;
}

// No step can be picked while the installer works.
function lockSteps(locked) {
    for (const go of $("steps").querySelectorAll("button")) go.disabled = locked;
}

function back(value) {
    lockSteps(true);
    $("back").disabled = true;
    $("next").hidden = false;
    send("back", { value });
}

function complain(text) {
    $("error").textContent = text;
    return null;
}

// Radio buttons. Nothing is picked beforehand unless it was picked here before: a yes, or a
// disk to erase, is always picked on purpose.
function radios(options, previous) {
    const picks = options.map(([value, text]) => {
        const pick = input("radio", value);
        pick.name = "pick";
        pick.checked = value === previous;
        const label = element("label", "", "option");
        label.append(pick, element("span", text));
        return { pick, label };
    });
    return {
        fields: picks.map(p => p.label),
        value: () => picks.find(p => p.pick.checked)?.pick.value ?? complain("Pick one."),
    };
}

function textAnswer(question) {
    const box = input("text", question.previous ?? question.default);
    if (question.key === "timezone") box.setAttribute("list", "zones");
    const value = () => {
        const [pattern, hint] = CHECKS[question.key] ?? [];
        const typed = box.value.trim();
        if (pattern && !pattern.test(typed)) return complain(hint);
        return typed || question.default;
    };
    return { fields: [box], value, focus: box };
}

function passwordAnswer() {
    const [first, second] = [input("password"), input("password")];
    first.placeholder = "Password";
    second.placeholder = "Again";
    const value = () => first.value && first.value === second.value
        ? first.value : complain("The two passwords are empty or not the same.");
    return { fields: [first, second], value, focus: first };
}

// Boxes to tick, under their category.
function multiAnswer(question) {
    const ticked = new Set((question.previous ?? question.default).split(","));
    const groups = new Map();
    const boxes = question.choices.map(choice => {
        const label = element("label");
        const tick = input("checkbox", choice.value);
        tick.checked = ticked.has(choice.value);
        label.append(tick, element("span", choice.value));
        if (!groups.has(choice.group)) groups.set(choice.group, []);
        groups.get(choice.group).push(label);
        return tick;
    });
    const fields = [...groups].map(([name, labels]) => {
        const group = element("fieldset");
        group.append(element("legend", name), ...labels);
        return group;
    });
    return { fields, value: () => boxes.filter(b => b.checked).map(b => b.value).join(",") || "none" };
}

const DRAW = {
    choose: q => radios(q.choices.map((c, i) => [String(i + 1), c.value]), q.previous),
    yesno: q => radios([["y", "Yes"], ["n", "No"]], q.previous),
    text: textAnswer,
    password: passwordAnswer,
    multi: multiAnswer,
    // The plan, without its heading line.
    approve: q => ({ fields: [element("pre", q.choices.map(c => c.value).filter(l => !l.startsWith("=")).join("\n"), "plan")] }),
};

// The log is long: it is put on screen at most a few times a second.
function drawLog() {
    if (drawing) return;
    drawing = true;
    setTimeout(() => {
        drawing = false;
        $("log").textContent = lines.join("\n");
        $("log").scrollTop = $("log").scrollHeight;
    }, 100);
}

function next() {
    if (!asked || !collect) return;
    const value = collect();
    if (value === null) return;
    $("next").disabled = true;
    send("answer", { key: asked.key, value });
}

// Takes the question off the screen while the installer works.
function wait(status) {
    asked = collect = null;
    context = [];
    $("question").hidden = true;
    $("answers").replaceChildren();
    $("status").textContent = status;
    $("back").disabled = true;
    $("next").disabled = true;
    $("install").hidden = true;
    lockSteps(true);
}

const screens = {
    zones(data) {
        $("zones").replaceChildren(...data.zones.map(zone => {
            const option = element("option");
            option.value = zone;
            return option;
        }));
    },
    line(data) {
        lines.push(data.line);
        if (lines.length > 3000) lines.splice(0, lines.length - 3000);
        context.push(data.line);
        if (context.length > 200) context.shift();
        drawLog();
    },
    question(question) {
        asked = question;
        rewinding = false;
        const approve = question.type === "approve";
        const made = DRAW[question.type](question);
        collect = made.value ?? null;
        // A button pressed on the last screen must not keep the keyboard for this one.
        document.activeElement?.blur();
        $("error").textContent = "";
        $("status").textContent = "";
        $("context").textContent = approve ? "" : context.join("\n").trim();
        $("context").hidden = !$("context").textContent;
        $("prompt").textContent = approve ? "Approval: check the plan. Nothing has been changed yet." : question.prompt;
        $("answers").replaceChildren(...made.fields);
        $("question").className = question.type;
        $("question").hidden = false;
        $("context").scrollTop = $("context").scrollHeight;
        $("back").disabled = !question.canBack;
        drawSteps(question.steps, approve ? "Approval" : NAMES[question.key] ?? question.prompt);
        $("next").hidden = approve;
        $("next").disabled = approve;
        $("install").hidden = !approve;
        $("close").hidden = !approve;
        $("close").textContent = "Cancel";
        // A second click meant for Next must not install.
        $("install").disabled = true;
        if (approve) setTimeout(() => { $("install").disabled = false; }, 1000);
        made.focus?.focus();
    },
    answered(data) {
        if (data.approved) {
            installing = true;
            $("output").open = true;
            $("close").hidden = true;
            $("steps").hidden = true;
        }
        wait(installing ? "Installing. This takes a while; do not turn the computer off." : rewinding ? "Going back..." : "Working...");
    },
    back() {
        rewinding = true;
        lines.push("--- Back ---");
        $("close").hidden = true;
        wait("Going back...");
    },
    ended(data) {
        wait(data.ok ? "Finished." : "It stopped before the end. The reason is under Details.");
        $("output").open = true;
        $("back").disabled = !data.canBack;
        drawSteps(data.steps, null);
        lockSteps(!data.canBack);
        $("next").hidden = true;
        $("close").hidden = false;
        $("close").textContent = "Close";
    },
};

$("next").addEventListener("click", next);
$("back").addEventListener("click", () => back());
$("install").addEventListener("click", () => {
    $("install").disabled = true;
    send("answer", { key: asked.key, value: "y" });
});
$("close").addEventListener("click", () => send("close"));
// Enter in a field is the same as Next. It never approves the plan.
$("question").addEventListener("submit", e => e.preventDefault());
$("question").addEventListener("keydown", e => {
    if (e.key === "Enter" && e.target.tagName === "INPUT") {
        e.preventDefault();
        next();
    }
});
window.external.receiveMessage(message => {
    const { kind, data } = JSON.parse(message);
    screens[kind](data);
});
send("start");
