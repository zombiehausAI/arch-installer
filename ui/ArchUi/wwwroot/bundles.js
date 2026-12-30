"use strict";
// The "Curated" part of the package screen: our apps and desktops, and your own bundles.

let curated = null; // as the app sent it
const chosenBundles = new Set();
let bundleAnchor = null;
let deleting = false;
let saving = []; // the packages a bundle is being made of
let adding = false; // to one that exists, rather than a new one
let target = ""; // the bundle "Add packages" was pressed on

const isInstalled = name => !!byName.get(name)?.installed;

function showView(name) {
    view = name;
    closeImport();
    chosenBundles.clear();
    bundleAnchor = null;
    deleting = false;
    $("save-bar").hidden = true;
    $("bundle-create").hidden = !!view;
    $("bundle-add").hidden = !!view;
    $("packagetable").hidden = !!view;
    $("bundleview").hidden = !view;
    drawFilters();
    if (view) {
        if (!curated) send("bundles");
        drawBundles();
    } else {
        draw();
    }
}

function partly(packages) {
    const have = packages.filter(p => isInstalled(p.name)).length;
    if (!have) return "not installed";
    return have === packages.length ? "installed" : `partly (${have} of ${packages.length})`;
}

// The rows of the view that is open.
function bundleRows() {
    if (!curated) return [];
    if (view === "apps") {
        return curated.apps.map(a => ({
            name: a.name, item: a, packages: a.packages, state: a.installed ? "installed" : partly(a.packages),
            note: [a.category, a.default ? "default" : "", a.removed && !a.installed ? "removed by you" : "",
                a.installed && a.locked ? "required" : ""].filter(Boolean).join(" · "),
        })).sort((a, b) => a.item.category.localeCompare(b.item.category) || a.name.localeCompare(b.name));
    }
    if (view === "desktops") {
        return curated.desktops.map(d => ({
            name: d.name, item: d, packages: d.packages, note: "",
            state: d.current ? "in use" : d.installed ? "installed" : "not installed",
        }));
    }
    return curated.mine.map(b => ({ name: b.name, item: b, packages: b.packages, state: partly(b.packages), note: "" }));
}

const chosenRows = () => bundleRows().filter(r => chosenBundles.has(r.name));

function chooseBundle(name, e) {
    const names = bundleRows().map(r => r.name);
    deleting = false;
    if (view === "apps" && e.shiftKey && names.includes(bundleAnchor)) {
        const [from, to] = [names.indexOf(bundleAnchor), names.indexOf(name)].sort((a, b) => a - b);
        if (!e.ctrlKey) chosenBundles.clear();
        for (const each of names.slice(from, to + 1)) chosenBundles.add(each);
    } else {
        // Only apps are marked several at a time.
        const add = view === "apps" && (e.ctrlKey || e.metaKey);
        if (!add) chosenBundles.clear();
        if (add && chosenBundles.has(name)) chosenBundles.delete(name);
        else chosenBundles.add(name);
        bundleAnchor = name;
    }
    drawBundles();
}

function drawBundles() {
    const words = $("term").value.toLowerCase().split(" ").filter(Boolean);
    const rows = bundleRows().filter(r => words.every(w =>
        r.name.toLowerCase().includes(w) || r.packages.some(p => p.name.includes(w))));
    $("bundle-list").replaceChildren(...rows.map(r => {
        const item = row(chosenBundles.has(r.name) ? "selected" : "", element("span", r.name, "name"),
            element("span", r.state), element("span", r.note, "dim"), element("span", r.packages.length === 1 ? "1 package" : `${r.packages.length} packages`, "dim"));
        item.addEventListener("click", e => chooseBundle(r.name, e));
        return item;
    }));
    drawBundleActions();
    drawBundleDetails();
}

function action(text, allowed, run) {
    const button = element("button", text);
    button.type = "button";
    button.disabled = !allowed;
    button.addEventListener("click", run);
    return button;
}

function drawBundleActions() {
    const rows = chosenRows();
    let buttons = [];
    if (view === "apps") {
        const add = rows.filter(r => !r.item.installed).map(r => r.name);
        const drop = rows.filter(r => r.item.installed && !r.item.locked).map(r => r.name);
        buttons = [
            action("Install", add.length, () => send("apppackages", { apps: add })),
            action("Remove", drop.length, () => openTask("apps", { apps: drop })),
        ];
    } else if (view === "desktops") {
        const d = rows[0]?.item;
        buttons = [
            action("Add", d && !d.installed, () => openTask("desktops", { desktop: d.name })),
            action("Remove", d && d.installed && !d.current, () => openTask("desktops", { desktop: d.name })),
        ];
    } else {
        const b = rows[0]?.item;
        const missing = b ? b.packages.filter(p => !isInstalled(p.name)) : [];
        buttons = [
            action("Create bundle…", true, () => startPicking("")),
            action("Import…", true, () => openImport()),
            action("Add to bundle…", !!b, () => startPicking(b.name)),
            action("Install", missing.length, () => reviewApps([], missing, { bundle: b.name })),
            action("Remove its packages", b?.removable.length, () => removeBundle(b, false)),
            action("Share…", !!b, () => send("bundleshare", { name: b.name })),
            action("Check for changes", !!b?.source, () => send("bundlecheck", { name: b.name })),
            action("Delete bundle…", !!b, () => { deleting = true; drawBundleDetails(); }),
            action("Open folder", true, () => send("bundlefolder")),
            action("Refresh", true, () => send("bundles")),
        ];
    }
    $("bundle-actions").replaceChildren(...buttons);
}

function removeBundle(b, andDelete) {
    reviewApps([], b.removable.map(name => ({ name, aur: byName.get(name)?.repo === "AUR" })),
        { action: "remove", bundle: b.name, drop: andDelete });
}

function drawBundleDetails() {
    const panel = $("bundle-details");
    const rows = chosenRows();
    panel.replaceChildren();
    if (curated?.error) panel.append(element("p", curated.error, "warning"));
    if (rows.length !== 1) {
        const hint = view === "mine" && curated && !curated.mine.length
            ? "No bundles yet. Press \"Create bundle\" and select the packages for it."
            : rows.length ? `${rows.length} selected.` : "Select one to see what is in it.";
        panel.append(element("p", hint));
        return;
    }
    const { name, item, packages } = rows[0];
    panel.append(element("h3", name));
    if (view === "mine" && item.source) panel.append(element("p", `From ${item.source}`, "dim"));
    if (deleting && view === "mine") {
        const ours = item.removable;
        panel.append(element("p", ours.length ? `This bundle installed: ${ours.join(", ")}` : "No package would be removed with it."));
        panel.append(action("Delete the bundle, keep the packages", true, () => send("bundledelete", { name, choice: "keep" })));
        if (ours.length) {
            panel.append(action("Remove those packages too", true, () => removeBundle(item, true)),
                action("Mark them as no longer needed", true, () => send("bundledelete", { name, choice: "release" })));
        }
        panel.append(action("Cancel", true, () => { deleting = false; drawBundleDetails(); }));
        return;
    }
    const list = element("ul");
    list.append(...packages.map(p => row("", element("span", p.name, "name"),
        element("span", isInstalled(p.name) ? "installed" : "not installed", "dim"), element("span", p.aur ? "AUR" : "", "dim"))));
    panel.append(list);
}

// From My bundles to the table, to select what goes in.
function startPicking(name) {
    target = name;
    showView("");
    $("error").textContent = "";
    note = name ? `select packages, then "Add to bundle" for ${name}` : `select packages, then "Create bundle"`;
    status();
}

// Create asks for a new name, Add for one of the bundles there are.
function openSave(packages, add) {
    saving = packages.map(p => ({ name: p.name, aur: p.repo === "AUR" }));
    adding = add;
    const count = saving.length === 1 ? "1 package" : `${saving.length} packages`;
    $("save-bar").hidden = false;
    $("save-label").textContent = add ? `Add ${count} to` : `Create a bundle of ${count}`;
    $("save-ok").textContent = add ? "Add" : "Create";
    $("save-name").hidden = add;
    $("save-into").hidden = !add;
    $("save-name").value = "";
    if (!add) $("save-name").focus?.();
    else if (!curated) send("bundles");
    drawChoices();
}

function drawChoices() {
    const names = (curated?.mine ?? []).map(b => b.name);
    $("save-into").replaceChildren(...names.map(name => {
        const option = element("option", name);
        option.value = name;
        return option;
    }));
    $("save-into").value = names.includes(target) ? target : names[0] ?? "";
    if (adding) {
        $("save-ok").disabled = !names.length;
        if (curated && !names.length) $("save-label").textContent = "There is no bundle yet. Use Create bundle.";
    } else {
        $("save-ok").disabled = false;
    }
}

function saveBundle() {
    send("bundlesave", {
        name: adding ? $("save-into").value : $("save-name").value.trim(),
        choice: adding ? "add" : "create",
        install: saving.filter(p => !p.aur).map(p => p.name),
        installAur: saving.filter(p => p.aur).map(p => p.name),
    });
}

Object.assign(screens, {
    bundles(result) {
        curated = result;
        if (!$("save-bar").hidden) drawChoices();
        if (view) drawBundles();
    },

    bundlesaved(result) {
        if (result.error) {
            $("error").textContent = result.error;
            return;
        }
        target = "";
        note = "";
        curated = null;
        showView("mine");
        chosenBundles.add(result.name);
        drawBundles();
    },

    bundledeleted(result) {
        chosenBundles.clear();
        deleting = false;
        // Released packages show as no longer needed, so the table is read again too.
        loadCatalog(false);
        send("bundles");
        // Last: asking for something clears the error line.
        if (result.error) $("error").textContent = result.error;
    },
});

$("bundle-create").addEventListener("click", () => openSave(pickedPackages(), false));
$("bundle-add").addEventListener("click", () => openSave(pickedPackages(), true));
$("save-ok").addEventListener("click", saveBundle);
$("save-cancel").addEventListener("click", () => { $("save-bar").hidden = true; });
$("save-name").addEventListener("keydown", e => { if (e.key === "Enter") saveBundle(); });
$("term").addEventListener("input", () => { if (view) drawBundles(); });
