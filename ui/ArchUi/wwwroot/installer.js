"use strict";
// The installer's questions, one at a time, under what it has said so far.

const $ = id => document.getElementById(id);
const lines = [];
let asked = null; // the question that waits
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

function button(text, run, className) {
    const made = element("button", text, className);
    made.type = "button";
    made.addEventListener("click", run);
    return made;
}

const answer = value => send("answer", { key: asked.key, value });

// What makes a text answer wrong before it is sent; the installer checks what it needs itself.
const CHECKS = {
    username: [/^[a-z_][a-z0-9_-]*$/, "A username starts with a lowercase letter and has no spaces."],
    hostname: [/^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$/i, "A computer name is letters, numbers and -."],
};

function textAnswer(question) {
    const box = input("text", question.default);
    if (question.key === "timezone") box.setAttribute("list", "zones");
    const next = () => {
        const [pattern, hint] = CHECKS[question.key] ?? [];
        const value = box.value.trim();
        if (pattern && !pattern.test(value)) {
            $("error").textContent = hint;
            return;
        }
        answer(value || question.default);
    };
    return { fields: [box, button("Next", next)], next, focus: box };
}

function passwordAnswer() {
    const [first, second] = [input("password"), input("password")];
    first.placeholder = "Password";
    second.placeholder = "Again";
    const next = () => {
        if (!first.value || first.value !== second.value) {
            $("error").textContent = "The two passwords are empty or not the same.";
            return;
        }
        answer(first.value);
    };
    return { fields: [first, second, button("Next", next)], next, focus: first };
}

// Boxes to tick, under their category.
function multiAnswer(question) {
    const ticked = new Set(question.default.split(","));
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
    const next = () => answer(boxes.filter(b => b.checked).map(b => b.value).join(",") || "none");
    return { fields: [...fields, button("Next", next)], next };
}

const DRAW = {
    choose: q => ({ fields: q.choices.map((c, i) => button(c.value, () => answer(String(i + 1)), "choice")) }),
    // No button has the focus: a yes is always pressed on purpose.
    yesno: q => ({
        fields: [button("Yes", () => answer("y"), q.key === "confirm" ? "danger" : ""), button("No", () => answer("n"))],
    }),
    text: textAnswer,
    password: passwordAnswer,
    multi: multiAnswer,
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
        drawLog();
    },
    question(question) {
        asked = question;
        const made = DRAW[question.type](question);
        $("error").textContent = "";
        $("status").textContent = "";
        $("prompt").textContent = question.prompt;
        $("answers").replaceChildren(...made.fields);
        $("question").className = question.type;
        $("question").hidden = false;
        // Enter in a field is the same as Next.
        $("question").onsubmit = e => { e.preventDefault(); made.next?.(); };
        $("question").onkeydown = e => { if (e.key === "Enter" && e.target.tagName === "INPUT") { e.preventDefault(); made.next?.(); } };
        made.focus?.focus();
        drawLog();
    },
    answered() {
        asked = null;
        $("question").hidden = true;
        $("answers").replaceChildren();
        $("status").textContent = "Working...";
    },
    ended(data) {
        $("question").hidden = true;
        $("status").textContent = data.ok ? "Finished." : "It stopped before the end. The reason is at the bottom of the text below.";
        $("close").hidden = false;
    },
};

$("close").addEventListener("click", () => send("close"));
window.external.receiveMessage(message => {
    const { kind, data } = JSON.parse(message);
    screens[kind](data);
});
send("start");
