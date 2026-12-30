"use strict";
// The package manager: every package in one table, marked for installation or removal.

let ROW = 24; // a table row in px; it grows with the font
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
let selected = null; // the row whose details are shown
const picked = new Set(); // rows selected together, for marking at once
let anchor = null; // where a Shift selection starts
let fullUpgrade = false;
let loading = false;
let aurLoading = false;

const bytes = n => !n ? "" : n < 1048576 ? `${Math.ceil(n / 1024)} KB`
    : n < 1073741824 ? `${(n / 1048576).toFixed(1)} MB` : `${(n / 1073741824).toFixed(1)} GB`;

let refreshing = false;
let slow;

// The banner over the table. "stale" greys the rows, which are not current while it is set.
function notice(text, { stale = false, retry = false } = {}) {
    $("reloading").hidden = !text;
    $("reloading-text").textContent = text;
    $("retry").hidden = !retry;
    $("browse").classList.toggle("stale", stale);
}

function loadCatalog(refresh) {
    loading = true;
    refreshing = refresh;
    $("reload-catalog").disabled = true;
    $("found-status").textContent = refresh ? "Fetching the package databases..." : "Reading the package list...";
    const stale = byName.size > 0;
    const what = stale ? "Refreshing the package list. The greyed rows are the old ones." : "Reading the package list...";
    notice(what, { stale });
    clearTimeout(slow);
    slow = setTimeout(() => notice(`${what} This is taking longer than usual.`, { stale }), 15000);
    send("catalog", { refresh });
}

// Waiting for the package list: what to do once it is there.
let afterCatalog = null;
// Apps whose packages are being installed, and the marks made for them.
let setupApps = [];
let appMarks = [];
// The own bundle being installed or removed, and whether it is deleted afterwards.
let pendingBundle = null;
// The bundle view that is open ("" is the table), and the views there are; see bundles.js.
let view = "";
const VIEWS = [["apps", "Apps"], ["desktops", "Desktops"], ["mine", "My bundles"]];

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
    pendingBundle = null;
    note = "";
    if (view) showView("");
    filter = "upgradable";
    drawFilters();
    afterCatalog = () => { markUpgrades(); direct = true; status(); };
    if (!loading) loadCatalog(true);
    document.querySelector('nav button[data-screen="packages"]').click();
}

// From a bundle: mark its packages and show the review.
function reviewApps(apps, packages, { action = "install", bundle = null, drop = false } = {}) {
    if (working) return;
    showPreview(false);
    direct = false;
    document.querySelector('nav button[data-screen="packages"]').click();
    const go = () => {
        setupApps = apps;
        pendingBundle = bundle && { bundle, drop };
        appMarks = packages.map(p => p.name);
        for (const p of packages) {
            // The AUR list may not be in yet.
            if (!byName.has(p.name)) {
                byName.set(p.name, {
                    name: p.name, installed: null, latest: "", repo: p.aur ? "AUR" : "extra", size: 0, description: "",
                    explicit: false, orphan: false, upgradable: false, category: "",
                });
            }
            marks.set(p.name, action);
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
    // A row that is filtered away is no longer selected.
    const visible = new Set(shown.map(p => p.name));
    for (const name of picked) if (!visible.has(name)) picked.delete(name);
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
    // Before the lists are all in, too: what is selected can go into a bundle.
    $("bundle-create").disabled = !picked.size;
    $("bundle-add").disabled = !picked.size;
    if (loading || aurLoading) return;
    const count = action => [...marks.values()].filter(a => a === action).length;
    const installed = [...byName.values()].filter(p => p.installed).length;
    $("found-status").textContent = (picked.size > 1 ? `${picked.size} selected · ` : "") + `${shown.length} listed · ${installed} installed · ` +
        `${count("install")} to install · ${count("upgrade")} to upgrade · ${count("remove")} to remove` +
        (fullUpgrade ? " · full system upgrade" : "") + (note ? ` · ${note}` : "");
    $("review").textContent = direct ? "Upgrade now" : "Apply…";
    $("review").disabled = marks.size === 0 && !fullUpgrade;
}

// What a click on the mark box does: undo, or the obvious change for the package.
// Unmarking a package also unmarks the optional dependencies ticked for it.
function unmark(name) {
    // Arch has no partial upgrades: leaving one repository package out drops the whole upgrade.
    if (marks.get(name) === "upgrade" && byName.get(name)?.repo !== "AUR") {
        fullUpgrade = false;
        for (const [other, action] of marks) {
            if (action === "upgrade" && byName.get(other)?.repo !== "AUR") marks.delete(other);
        }
    }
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

// One action, or none to unmark, for every package given.
function mark(packages, action) {
    direct = false;
    // Repository packages only upgrade together.
    if (action === "upgrade" && packages.some(p => p.repo !== "AUR")) return markUpgrades();
    for (const p of packages) {
        if (action) marks.set(p.name, action);
        else unmark(p.name);
    }
    draw();
    status();
}

// Space on several rows: the obvious change for those not marked yet, else unmark them all.
function toggleAll(packages) {
    const open = packages.filter(p => !marks.has(p.name));
    direct = false;
    for (const p of open.length ? open : packages) {
        if (open.length) marks.set(p.name, p.installed ? "remove" : "install");
        else unmark(p.name);
    }
    draw();
    status();
}

const pickedPackages = () => shown.filter(p => picked.has(p.name));

// A click or arrow key: alone it selects one row, Ctrl adds or takes out, Shift selects a range.
function pick(name, { shiftKey = false, ctrlKey = false, metaKey = false } = {}) {
    const from = shown.findIndex(p => p.name === anchor);
    if (shiftKey && from >= 0) {
        const to = shown.findIndex(p => p.name === name);
        if (!ctrlKey && !metaKey) picked.clear();
        for (const p of shown.slice(Math.min(from, to), Math.max(from, to) + 1)) picked.add(p.name);
    } else {
        if (!ctrlKey && !metaKey) picked.clear();
        if (picked.has(name)) picked.delete(name);
        else picked.add(name);
        anchor = name;
    }
    select(name);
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
        const line = element("div", "", `line${picked.has(p.name) ? " selected" : ""}`);
        line.setAttribute("aria-selected", picked.has(p.name));
        line.setAttribute("role", "row");
        line.style.top = `${(first + i) * ROW}px`;
        const box = element("span", boxText[boxOf(p)], `box ${boxOf(p)}`);
        box.title = boxTitle[boxOf(p)];
        box.addEventListener("click", e => { e.stopPropagation(); toggle(p); });
        line.append(box, element("span", p.name, "name"), element("span", p.installed ?? ""), element("span", p.latest),
            element("span", p.repo), element("span", bytes(p.size), "number"),
            element("span", p.repo === "AUR" ? String(p.votes ?? "") : "", "number"), element("span", p.description));
        line.addEventListener("click", e => pick(p.name, e));
        line.addEventListener("dblclick", () => toggle(p));
        line.addEventListener("contextmenu", e => {
            e.preventDefault();
            // Inside the selection the menu is for all of it; outside, for that row alone.
            if (!picked.has(p.name)) pick(p.name);
            openMenu(e.clientX, e.clientY);
        });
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

function move(step, shiftKey) {
    if (!shown.length) return;
    const at = shown.findIndex(p => p.name === selected);
    const next = Math.min(shown.length - 1, Math.max(0, at + step));
    const table = $("table");
    if (next * ROW < table.scrollTop) table.scrollTop = next * ROW;
    if ((next + 1) * ROW > table.scrollTop + table.clientHeight) table.scrollTop = (next + 1) * ROW - table.clientHeight;
    pick(shown[next].name, { shiftKey });
}

function openMenu(x, y) {
    const packages = pickedPackages();
    const several = packages.length > 1;
    const item = (verb, those, action) => [several && those.length ? `${verb} (${those.length})` : verb,
        those.length > 0, () => mark(those, action)];
    const items = [
        item("Mark for installation", packages.filter(p => !p.installed), "install"),
        item("Mark for upgrade", packages.filter(p => p.upgradable), "upgrade"),
        item("Mark for removal", packages.filter(p => p.installed), "remove"),
        item("Unmark", packages.filter(p => marks.has(p.name)), null),
        [several ? `Create bundle (${packages.length})…` : "Create bundle…", packages.length > 0, () => openSave(packages, false)],
        [several ? `Add to bundle (${packages.length})…` : "Add to bundle…", packages.length > 0, () => openSave(packages, true)],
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
    $("menu").style.top = `${Math.min(y, window.innerHeight - 190)}px`;
}

function filterButton(text, current, choose) {
    const button = element("button", text);
    button.type = "button";
    if (current) button.setAttribute("aria-current", "true");
    button.addEventListener("click", choose);
    return button;
}

function drawFilters() {
    const open = view;
    const top = [element("h2", "Curated"), ...VIEWS.map(([id, text]) => filterButton(text, id === open, () => showView(id)))];
    $("filters").replaceChildren(...top, ...FILTERS.flatMap(([title, list]) => [element("h2", title),
        ...list.map(([id, text]) => filterButton(text, !open && id === filter, () => {
            filter = id;
            if (open) showView("");
            drawFilters();
            refilter();
        }))]));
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
        clearTimeout(slow);
        $("reload-catalog").disabled = false;
        notice(result.error ?? "", { retry: !!result.error });
        byName.clear();
        for (const p of result.entries) byName.set(p.name, p);
        setOrigins(result.repos);
        refilter();
        // The AUR rows were thrown away with the rest, so they are asked for again.
        loadAur(refreshing);
        // What is installed may have changed, so the bundles are looked up again.
        if (curated) send("bundles");
        if (view) drawBundles();
        if (result.error) $("found-status").textContent = result.error;
        if (afterCatalog) {
            const next = afterCatalog;
            afterCatalog = null;
            next();
        }
    },
    // No new list: the old rows stay, greyed, with a way to ask again.
    catalogfailed(result) {
        loading = false;
        clearTimeout(slow);
        afterCatalog = null;
        $("reload-catalog").disabled = false;
        notice(`Could not refresh the package list: ${result.error}`, { stale: byName.size > 0, retry: true });
        status();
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
    const several = picked.size > 1 ? pickedPackages() : null;
    const p = byName.get(selected);
    if (e.key === "ArrowDown") move(1, e.shiftKey);
    else if (e.key === "ArrowUp") move(-1, e.shiftKey);
    else if (e.key === " " && several) toggleAll(several);
    else if (e.key === " " && p) toggle(p);
    else return;
    e.preventDefault();
});
window.addEventListener("resize", draw);
document.addEventListener("click", () => { $("menu").hidden = true; });
$("reload-catalog").addEventListener("click", () => loadCatalog(true));
$("retry").addEventListener("click", () => loadCatalog(true));
$("mark-upgrades").addEventListener("click", markUpgrades);
document.querySelector('nav button[data-screen="packages"]').addEventListener("click", () => {
    if (!byName.size && !loading) loadCatalog(false);
    else draw();
});
drawFilters();
drawHead();
