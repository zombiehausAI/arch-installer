"use strict";
// The package manager: every package in one table, marked for installation or removal.

const ROW = 24;
const FILTERS = [
    ["Status", [
        ["all", "All", () => true],
        ["installed", "Installed", p => p.installed],
        ["absent", "Not installed", p => !p.installed],
        ["upgradable", "Upgradable", p => p.upgradable],
        ["explicit", "Installed by you", p => p.explicit],
        ["orphans", "No longer needed", p => p.orphan],
        ["marked", "Marked changes", p => marks.has(p.name)],
    ]],
    ["Origin", []], // filled from the enabled repositories
    // Only desktop applications have a category (Arch's AppStream data).
    ["Categories", [["Game", "Games"], ["Network", "Internet"], ["AudioVideo", "Sound & video"], ["Graphics", "Graphics"],
        ["Office", "Office"], ["Development", "Development"], ["Education", "Education"], ["Science", "Science"],
        ["Utility", "Accessories"], ["System", "System"], ["Settings", "Settings"]]
        .map(([id, text]) => [id, text, p => p.category === id])],
];
const COLUMNS = [["", "name"], ["Package", "name"], ["Installed", "installed"], ["Latest", "latest"],
    ["Origin", "repo"], ["Size", "size"], ["Votes", "votes"], ["Description", "description"]];

// One entry for each enabled repository, and "local" for packages from none of them.
function setOrigins(repos) {
    const names = [...repos];
    if ([...byName.values()].some(p => p.repo === "local")) names.push("local");
    FILTERS[1][1] = names.map(r => [r, r, p => p.repo === r]);
    if (!FILTERS.some(([, list]) => list.some(([id]) => id === filter))) filter = "all";
    drawFilters();
}

const marks = new Map(); // name -> "install" | "upgrade" | "remove"
const byName = new Map();
let shown = [];
let filter = "all";
let sort = { key: "name", up: true };
let selected = null;
let fullUpgrade = false;
let loading = false;
let aurLoading = false;

const bytes = n => !n ? "" : n < 1048576 ? `${Math.ceil(n / 1024)} KB`
    : n < 1073741824 ? `${(n / 1048576).toFixed(1)} MB` : `${(n / 1073741824).toFixed(1)} GB`;

let refreshing = false;

function loadCatalog(refresh) {
    loading = true;
    refreshing = refresh;
    $("reload-catalog").disabled = true;
    $("found-status").textContent = refresh ? "Fetching the package databases..." : "Reading the package list...";
    send("catalog", { refresh });
}

// Waiting for the package list: what to do once it is there.
let afterCatalog = null;
// Apps whose packages are being installed, and the marks made for them.
let setupApps = [];
let appMarks = [];

// Set by "Update now": the whole upgrade and nothing else, so it can start from the table.
let direct = false;
// Shown in the status bar after an upgrade.
let note = "";

// From the Updates screen: the newest package lists, showing what can be upgraded, all marked.
function upgradeAll() {
    if (working) return;
    showPreview(false);
    marks.clear();
    extraOf.clear();
    appMarks = [];
    setupApps = [];
    note = "";
    filter = "upgradable";
    drawFilters();
    afterCatalog = () => { markUpgrades(); direct = true; status(); };
    if (!loading) loadCatalog(true);
    document.querySelector('nav button[data-screen="packages"]').click();
}

// From the Apps screen: mark what the apps need and show the review.
function reviewApps(apps, packages) {
    if (working) return;
    showPreview(false);
    direct = false;
    document.querySelector('nav button[data-screen="packages"]').click();
    const go = () => {
        setupApps = apps;
        appMarks = packages.map(p => p.name);
        for (const p of packages) {
            // The AUR list may not be in yet.
            if (!byName.has(p.name)) {
                byName.set(p.name, {
                    name: p.name, installed: null, latest: "", repo: p.aur ? "AUR" : "extra", size: 0, description: "",
                    explicit: false, orphan: false, upgradable: false, category: "",
                });
            }
            marks.set(p.name, "install");
        }
        draw();
        status();
        requestPlan();
    };
    if (byName.size && !loading) go();
    else {
        afterCatalog = go;
        if (!loading) loadCatalog(false);
    }
}

function refilter() {
    const words = $("term").value.toLowerCase().split(" ").filter(Boolean);
    const test = FILTERS.flatMap(([, list]) => list).find(([id]) => id === filter)[2];
    const name = words[0] ?? "";
    // Exact name, then names that start with the search, then the column that was clicked.
    const rank = p => !name ? 0 : p.name === name ? 0 : p.name.startsWith(name) ? 1 : p.name.includes(name) ? 2 : 3;
    shown = [...byName.values()]
        .filter(p => test(p) && words.every(w => p.name.includes(w) || p.description.toLowerCase().includes(w)))
        .sort((a, b) => {
            const x = a[sort.key] ?? "", y = b[sort.key] ?? "";
            // Plain comparison: localeCompare is too slow for this many rows.
            const order = x < y ? -1 : x > y ? 1 : 0;
            return rank(a) - rank(b) || (sort.up ? order : -order);
        });
    $("table").scrollTop = 0;
    draw();
    status();
}

// The whole AUR goes into the table after the repositories, to browse as they are.
function loadAur(refresh) {
    if (aurLoading) return;
    aurLoading = true;
    $("found-status").textContent = "Fetching the AUR list...";
    send("aurlist", { refresh });
}

function status() {
    if (loading || aurLoading) return;
    const count = action => [...marks.values()].filter(a => a === action).length;
    const installed = [...byName.values()].filter(p => p.installed).length;
    $("found-status").textContent = `${shown.length} listed · ${installed} installed · ` +
        `${count("install")} to install · ${count("upgrade")} to upgrade · ${count("remove")} to remove` +
        (fullUpgrade ? " · full system upgrade" : "") + (note ? ` · ${note}` : "");
    $("review").textContent = direct ? "Upgrade now" : "Apply…";
    $("review").disabled = marks.size === 0 && !fullUpgrade;
}

// What a click on the mark box does: undo, or the obvious change for the package.
// Unmarking a package also unmarks the optional dependencies ticked for it.
function unmark(name) {
    marks.delete(name);
    extraOf.delete(name);
    for (const [extra, of] of extraOf) if (of === name) unmark(extra);
}

function toggle(p) {
    direct = false;
    if (marks.has(p.name)) unmark(p.name);
    else marks.set(p.name, p.installed ? "remove" : "install");
    draw();
    status();
}

function mark(p, action) {
    direct = false;
    if (action) marks.set(p.name, action);
    else unmark(p.name);
    draw();
    status();
}

function markUpgrades() {
    fullUpgrade = true;
    // Repository packages upgrade together; AUR ones are built again, so each is marked.
    for (const p of byName.values()) if (p.upgradable) marks.set(p.name, "upgrade");
    draw();
    status();
}

const boxOf = p => marks.get(p.name) ?? (p.upgradable ? "old" : p.installed ? "have" : "none");
const boxText = { install: "+", upgrade: "↑", remove: "✕", old: "↑", have: "", none: "" };
const boxTitle = {
    install: "Marked for installation", upgrade: "Marked for upgrade", remove: "Marked for removal",
    old: "Installed, upgrade available", have: "Installed", none: "Not installed",
};

function draw() {
    const table = $("table");
    const first = Math.max(0, Math.floor(table.scrollTop / ROW) - 5);
    const rows = shown.slice(first, first + Math.ceil(table.clientHeight / ROW) + 10);
    // Only the rows in view exist: there are some fifteen thousand packages.
    $("rows").style.height = `${shown.length * ROW}px`;
    $("rows").replaceChildren(...rows.map((p, i) => {
        const line = element("div", "", `line${p.name === selected ? " selected" : ""}`);
        line.setAttribute("role", "row");
        line.style.top = `${(first + i) * ROW}px`;
        const box = element("span", boxText[boxOf(p)], `box ${boxOf(p)}`);
        box.title = boxTitle[boxOf(p)];
        box.addEventListener("click", e => { e.stopPropagation(); toggle(p); });
        line.append(box, element("span", p.name, "name"), element("span", p.installed ?? ""), element("span", p.latest),
            element("span", p.repo), element("span", bytes(p.size), "number"),
            element("span", p.repo === "AUR" ? String(p.votes ?? "") : "", "number"), element("span", p.description));
        line.addEventListener("click", () => select(p.name));
        line.addEventListener("dblclick", () => toggle(p));
        line.addEventListener("contextmenu", e => { e.preventDefault(); select(p.name); openMenu(p, e.clientX, e.clientY); });
        return line;
    }));
}

let looking;
function select(name) {
    if (selected === name) return;
    selected = name;
    draw();
    $("details").textContent = "Looking...";
    // Waits a moment, so that holding an arrow key does not look up every package passed.
    clearTimeout(looking);
    const aur = byName.get(name).repo === "AUR";
    looking = setTimeout(() => send("details", { name, aur }), 250);
}

function move(step) {
    if (!shown.length) return;
    const at = shown.findIndex(p => p.name === selected);
    const next = Math.min(shown.length - 1, Math.max(0, at + step));
    const table = $("table");
    if (next * ROW < table.scrollTop) table.scrollTop = next * ROW;
    if ((next + 1) * ROW > table.scrollTop + table.clientHeight) table.scrollTop = (next + 1) * ROW - table.clientHeight;
    select(shown[next].name);
}

function openMenu(p, x, y) {
    const items = [
        ["Mark for installation", !p.installed, () => mark(p, "install")],
        ["Mark for upgrade", p.upgradable, () => p.repo === "AUR" ? mark(p, "upgrade") : markUpgrades()],
        ["Mark for removal", p.installed, () => mark(p, "remove")],
        ["Unmark", marks.has(p.name), () => mark(p, null)],
    ];
    $("menu").replaceChildren(...items.map(([text, allowed, run]) => {
        const button = element("button", text);
        button.type = "button";
        button.disabled = !allowed;
        button.addEventListener("click", run);
        return row("", button);
    }));
    $("menu").hidden = false;
    $("menu").style.left = `${Math.min(x, window.innerWidth - 220)}px`;
    $("menu").style.top = `${Math.min(y, window.innerHeight - 160)}px`;
}

function drawFilters() {
    $("filters").replaceChildren(...FILTERS.flatMap(([title, list]) => [element("h2", title), ...list.map(([id, text]) => {
        const button = element("button", text);
        button.type = "button";
        if (id === filter) button.setAttribute("aria-current", "true");
        button.addEventListener("click", () => { filter = id; drawFilters(); refilter(); });
        return button;
    })]));
}

function drawHead() {
    $("head").replaceChildren(...COLUMNS.map(([text, key], i) => {
        const cell = element("button", text + (i && sort.key === key ? (sort.up ? " ▲" : " ▼") : ""));
        cell.type = "button";
        cell.addEventListener("click", () => {
            sort = { key, up: sort.key === key ? !sort.up : true };
            drawHead();
            refilter();
        });
        return cell;
    }));
}

Object.assign(screens, {
    catalog(result) {
        loading = false;
        $("reload-catalog").disabled = false;
        byName.clear();
        for (const p of result.entries) byName.set(p.name, p);
        setOrigins(result.repos);
        refilter();
        // The AUR rows were thrown away with the rest, so they are asked for again.
        loadAur(refreshing);
        if (result.error) $("found-status").textContent = result.error;
        if (afterCatalog) {
            const next = afterCatalog;
            afterCatalog = null;
            next();
        }
    },
    aur(result) {
        for (const [name, latest, description, votes, category] of result.rows) {
            const have = byName.get(name);
            if (have) {
                if (have.repo === "AUR") {
                    have.votes = votes;
                    have.category ||= category;
                }
                continue;
            }
            byName.set(name, {
                name, installed: null, latest, repo: "AUR", size: 0, description, votes,
                explicit: false, orphan: false, upgradable: false, category,
            });
        }
        if (!result.done) return;
        aurLoading = false;
        for (const name of marks.keys()) if (!byName.has(name)) marks.delete(name);
        refilter();
        if (result.error) $("found-status").textContent = result.error;
    },
});

let typing;
$("term").addEventListener("input", () => {
    clearTimeout(typing);
    typing = setTimeout(refilter, 200);
});
$("table").addEventListener("scroll", () => { $("menu").hidden = true; draw(); });
$("table").addEventListener("keydown", e => {
    const p = byName.get(selected);
    if (e.key === "ArrowDown") move(1);
    else if (e.key === "ArrowUp") move(-1);
    else if (e.key === " " && p) toggle(p);
    else return;
    e.preventDefault();
});
window.addEventListener("resize", draw);
document.addEventListener("click", () => { $("menu").hidden = true; });
$("reload-catalog").addEventListener("click", () => loadCatalog(true));
$("mark-upgrades").addEventListener("click", markUpgrades);
document.querySelector('nav button[data-screen="packages"]').addEventListener("click", () => {
    if (!byName.size && !loading) loadCatalog(false);
    else draw();
});
drawFilters();
drawHead();
