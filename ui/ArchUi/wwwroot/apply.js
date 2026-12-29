"use strict";
// The details pane of the package manager, and the preview and apply steps.

let shownDetails = null;
let tab = "description";
let working = false;

const DEPENDENCY_FIELDS = ["Depends On", "Build needs", "Optional Deps", "Required By", "Optional For", "Conflicts With", "Provides"];

function drawDetails() {
    const d = shownDetails;
    if (!d) return;
    const panel = $("details");
    panel.replaceChildren();
    if (tab === "files") {
        panel.append(element("pre", d.installed ? d.files.join("\n") : "Files are listed once the package is installed."));
        return;
    }
    if (tab === "recipe") {
        if (!d.recipe.length) panel.append(element("p", "No build recipe to show."));
        for (const file of d.recipe) panel.append(element("h3", file.name), element("pre", file.text));
        return;
    }
    const wanted = d.fields.filter(f => DEPENDENCY_FIELDS.includes(f.name) === (tab === "dependencies") && f.name !== "Name");
    const description = d.fields.find(f => f.name === "Description");
    panel.append(element("h3", d.name));
    if (tab === "description" && description) panel.append(element("p", description.value));
    if (tab === "description" && d.source === "AUR") {
        panel.append(element("p", "AUR packages are uploaded by users and are not checked by Arch. Read the build recipe before installing.", "note"));
        for (const warning of d.warnings) panel.append(element("p", `⚠ ${warning}`, "warning"));
        for (const link of d.links) {
            const open = element("button", link.startsWith("https://aur.archlinux.org/") ? "Open AUR page (comments)" : "Open website");
            open.type = "button";
            open.title = link;
            open.addEventListener("click", () => send("open", { link }));
            panel.append(open);
        }
    }
    // Optional dependencies can be ticked along with the package.
    if (tab === "dependencies") {
        const offered = d.optional.filter(n => byName.has(n) && !byName.get(n).installed).map(name => ({ name }));
        if (offered.length) {
            const boxes = element("ul");
            boxes.append(...checklist(offered, (e, on) => tickExtra(e.name, d.name, on, "install"),
                () => { draw(); status(); drawDetails(); }, e => [element("span", e.name)]));
            panel.append(boxes);
        }
    }
    const list = element("dl");
    for (const field of wanted) {
        if (field !== description) list.append(element("dt", field.name), element("dd", field.value));
    }
    panel.append(list);
}

for (const button of document.querySelectorAll(".subtabs button")) {
    button.addEventListener("click", () => {
        tab = button.dataset.tab;
        for (const other of document.querySelectorAll(".subtabs button")) other.removeAttribute("aria-current");
        button.setAttribute("aria-current", "page");
        drawDetails();
    });
}

function showPreview(on) {
    $("preview").hidden = !on;
    $("browse").hidden = on;
    if (!on) draw();
}

function block(title, items) {
    const list = element("ul");
    list.append(...items);
    return [element("h2", title), list];
}

const changeRow = c => {
    const old = byName.get(c.name)?.installed;
    return row("", element("span", c.name, "grow"), element("span", old && old !== c.version ? `${old} → ${c.version}` : c.version, "dim"),
        element("span", bytes(c.size), "dim"));
};

// Which optional dependencies were ticked, and for which package.
const extraOf = new Map();

function tickExtra(name, of, on, action) {
    if (!on) {
        unmark(name);
        return;
    }
    marks.set(name, action);
    extraOf.set(name, of);
}

// One row with a checkbox for each entry, below one that ticks them all.
function checklist(offered, tick, changed, text) {
    const line = (checked, onChange, content) => {
        const box = element("input");
        box.type = "checkbox";
        box.checked = checked;
        box.addEventListener("change", () => { onChange(box.checked); changed(); });
        const label = element("label");
        label.append(box, ...content);
        return { box, item: row("", label) };
    };
    const ticked = offered.filter(e => marks.has(e.name)).length;
    const all = line(ticked === offered.length, on => offered.forEach(e => tick(e, on)),
        [element("strong", `All ${offered.length}`)]);
    all.box.indeterminate = ticked > 0 && ticked < offered.length;
    return [all.item, ...offered.map(e => line(marks.has(e.name), on => tick(e, on), text(e)).item)];
}

// The optional dependencies of what is being installed or removed, to tick along.
function offerExtras(extras) {
    for (const [installed, title] of [[false, "Optional dependencies: tick to install them too"],
        [true, "Optional dependencies: tick to remove them too"]]) {
        // Not the optional ones of an optional one: ticking all would keep growing the list.
        const offered = extras.filter(e => e.installed === installed && byName.has(e.name)
            && (marks.has(e.name) || !extraOf.has(e.of)));
        if (!offered.length) continue;
        $("plan").append(...block(title, checklist(offered,
            (e, on) => tickExtra(e.name, e.of, on, installed ? "remove" : "install"),
            () => { draw(); status(); requestPlan(); },
            e => [element("span", e.name), element("span", [`for ${e.of}`, e.why, e.note].filter(Boolean).join(" · "), "dim")])));
    }
}

Object.assign(screens, {
    details(d) {
        if (d.name !== selected) return;
        shownDetails = d;
        const recipe = document.querySelector('[data-tab="recipe"]');
        recipe.hidden = d.source !== "AUR";
        if (recipe.hidden && tab === "recipe") document.querySelector('[data-tab="description"]').click();
        drawDetails();
    },

    plan(p) {
        $("plan").replaceChildren();
        $("apply").disabled = true;
        if (p.error) {
            $("preview-status").textContent = p.error;
            return;
        }
        const total = p.added.reduce((sum, c) => sum + c.size, 0);
        $("preview-status").textContent = [
            p.removed.length ? `${p.removed.length} package(s) will be removed.` : "",
            p.added.length ? `${p.added.length} package(s) will be installed or updated (${bytes(total) || "nothing"} to download).` : "",
            p.recipes.length ? `${p.recipes.length} AUR package(s) will be built.` : "",
            p.setup.length ? `Then these apps are set up: ${p.setup.join(", ")}.` : "",
            p.removed.length || p.added.length || p.recipes.length || p.setup.length ? "Press Apply to start; you are asked for your password." : "There is nothing to do.",
        ].filter(Boolean).join(" ");
        offerExtras(p.extras);
        if (p.removed.length) $("plan").append(...block("Removed, with dependencies nothing else needs", p.removed.map(changeRow)));
        if (p.news.length) {
            $("plan").append(...block("Arch news: read it, the whole system is updated too", p.news.map(n =>
                row("", element("span", n.date, "dim"), element("span", n.title, "grow")))));
        }
        if (p.added.length) $("plan").append(...block("Installed and updated", p.added.map(changeRow)));

        const boxes = [];
        const nothing = !p.removed.length && !p.added.length && !p.recipes.length && !p.setup.length;
        const ready = () => { $("apply").disabled = nothing || !boxes.every(box => box.checked); };
        for (const recipe of p.recipes) {
            $("plan").append(element("h2", `AUR: ${recipe.wanted.join(", ")}`),
                element("p", "Anyone can publish in the AUR. These files run on your computer: read them."));
            for (const file of recipe.files) {
                const fold = element("details");
                fold.open = file.name === "PKGBUILD";
                fold.append(element("summary", file.name), element("pre", file.text));
                $("plan").append(fold);
            }
            if (recipe.keys.length) {
                $("plan").append(element("p", `Signing keys added to your GPG keyring, to check the downloads: ${recipe.keys.join(", ")}`));
            }
            const box = element("input");
            box.type = "checkbox";
            box.addEventListener("change", ready);
            boxes.push(box);
            const label = element("label");
            label.append(box, element("span", `I have read the files of ${recipe.base} and trust them.`));
            $("plan").append(label);
        }
        ready();
        // "Upgrade now" was the go-ahead. Build recipes still have to be read, and removals seen.
        if (direct && !$("preview").hidden && !p.recipes.length && !p.removed.length && !nothing) $("apply").click();
    },

    log(result) {
        const log = $("log");
        log.hidden = false;
        log.textContent += `${result.line}\n`;
        log.scrollTop = log.scrollHeight;
    },

    applied(result) {
        working = false;
        $("back").disabled = false;
        $("preview-status").textContent = result.error ? `${result.error} See the log below.` : "Done.";
        const upgraded = !result.error && fullUpgrade;
        if (!result.error) {
            marks.clear();
            extraOf.clear();
            appMarks = [];
            setupApps = [];
            pendingBundle = null;
            fullUpgrade = false;
            direct = false;
        }
        // Whatever happened, show the system as it is now.
        loaded.delete("updates");
        $("update").disabled = true;
        shownDetails = null;
        selected = null;
        $("details").textContent = "Select a package.";
        // After an upgrade: back to the table, with fresh lists so that nothing shows as waiting.
        if (upgraded) {
            note = "upgrade finished";
            showPreview(false);
        }
        loadCatalog(upgraded);
    },
});

function requestPlan() {
    note = "";
    $("preview-title").textContent = "Review changes";
    showPreview(true);
    $("plan").replaceChildren();
    $("log").hidden = true;
    $("log").textContent = "";
    $("apply").disabled = true;
    $("preview-status").textContent = "Working out what would change...";
    const names = (actions, aur) => [...marks]
        .filter(([name, action]) => actions.includes(action) && ((byName.get(name)?.repo ?? "AUR") === "AUR") === aur)
        .map(([name]) => name);
    send("plan", {
        install: names(["install"], false),
        installAur: names(["install", "upgrade"], true),
        remove: [...names(["remove"], false), ...names(["remove"], true)],
        upgrade: fullUpgrade,
        setup: setupApps,
        ...pendingBundle,
    });
}
$("review").addEventListener("click", requestPlan);
$("back").addEventListener("click", () => {
    if (working) return;
    afterCatalog = null;
    // Leaving the review of an app install takes its marks back.
    for (const name of appMarks) unmark(name);
    appMarks = [];
    setupApps = [];
    pendingBundle = null;
    showPreview(false);
    status();
});
$("apply").addEventListener("click", () => {
    working = true;
    $("preview-title").textContent = fullUpgrade ? "Upgrading" : "Applying changes";
    $("apply").disabled = true;
    $("back").disabled = true;
    $("plan").replaceChildren();
    $("log").hidden = false;
    $("preview-status").textContent = "Working. Do not turn the computer off.";
    send("apply");
});

// The last script: the page is ready to be told things.
send("ready");
