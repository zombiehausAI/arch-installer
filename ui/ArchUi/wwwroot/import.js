"use strict";
// Bundles from a link, a pasted list, a file or this PC, and sharing them.

let importPackages = [];
let shareName = "";

function openImport() {
    $("bundleview").hidden = true;
    $("sharer").hidden = true;
    $("importer").hidden = false;
    $("import-preview").hidden = true;
    $("import-files").replaceChildren();
    $("import-status").textContent = "Only package names are read from a list. You see them all before anything is saved.";
}

// Back to whatever the view shows; showView decides whether that is the bundles.
function closeImport() {
    const open = !$("importer").hidden || !$("sharer").hidden;
    $("importer").hidden = true;
    $("sharer").hidden = true;
    if (open) $("bundleview").hidden = !view;
}

function importing(command, extra) {
    $("import-preview").hidden = true;
    $("import-status").textContent = "Reading…";
    send(command, extra);
}

function packageLine(p) {
    const tick = box(p.name, true, () => {});
    importPackages.push({ ...p, tick: tick.children[0] });
    return row("", tick, element("span", p.aur ? "AUR" : "", "dim"), element("span", p.installed ? "installed" : "", "dim"));
}

function saveImport() {
    const name = $("import-name").value.trim();
    if (!name) {
        $("error").textContent = "Give the bundle a name.";
        return;
    }
    const ticked = importPackages.filter(p => p.tick.checked);
    send("importsave", {
        name,
        install: ticked.filter(p => !p.aur).map(p => p.name),
        installAur: ticked.filter(p => p.aur).map(p => p.name),
    });
}

Object.assign(screens, {
    importfiles(result) {
        $("import-status").textContent = result.error ?? "Which file is the list?";
        $("import-files").replaceChildren(...result.files.map(name => row("",
            button(name, () => importing("importfile", { name })))));
    },

    importpreview(result) {
        if (result.error) {
            $("import-status").textContent = result.error;
            return;
        }
        const aur = result.packages.filter(p => p.aur).length;
        const notes = [`${result.packages.length} packages, ${aur} of them from the AUR. Untick what you do not want.`];
        if (aur) notes.push("AUR packages are made by users: their build recipes are shown before they are installed.");
        if (result.unknown.length) notes.push(`Left out, not found: ${result.unknown.join(", ")}`);
        $("import-status").textContent = notes.join(" ");
        importPackages = [];
        $("import-packages").replaceChildren(...result.packages.map(packageLine));
        $("import-preview").hidden = false;
    },

    bundleshare(result) {
        shareName = result.name;
        $("bundleview").hidden = true;
        $("sharer").hidden = false;
        $("share-title").textContent = `${result.name}: paste this into a gist or a message, or save it as a file.`;
        $("share-text").value = result.text;
    },

    bundlechanges(result) {
        if (result.error) {
            $("error").textContent = result.error;
            return;
        }
        const panel = $("bundle-details");
        panel.replaceChildren(element("h3", result.name));
        if (!result.added.length && !result.removed.length) {
            panel.append(element("p", "It is the same as where it came from."));
            return;
        }
        const update = choice => () => send("bundleupdate", { name: result.name, choice });
        if (result.added.length) {
            panel.append(element("p", `New there: ${result.added.map(p => p.aur ? `${p.name} (AUR)` : p.name).join(", ")}`));
        }
        if (result.removed.length) panel.append(element("p", `In yours but not there: ${result.removed.join(", ")}`));
        if (result.added.length) panel.append(button("Add the new ones", update("add")));
        panel.append(button("Make it match", update("match")), button("Leave it", drawBundleDetails));
    },
});

$("import-get").addEventListener("click", () => importing("importlink", { link: $("import-link").value }));
$("import-link").addEventListener("keydown", e => { if (e.key === "Enter") $("import-get").click(); });
$("import-read").addEventListener("click", () => importing("importtext", { term: $("import-text").value }));
$("import-installed").addEventListener("click", () => importing("importinstalled"));
$("import-file").addEventListener("change", () => {
    const file = $("import-file").files[0];
    if (!file) return;
    if (file.size > 200000) {
        $("error").textContent = "That is too large to be a package list.";
        return;
    }
    file.text().then(text => importing("importtext", { term: text }));
});
$("import-save").addEventListener("click", saveImport);
$("import-close").addEventListener("click", closeImport);
$("share-close").addEventListener("click", closeImport);
$("share-copy").addEventListener("click", () => {
    $("share-text").select();
    document.execCommand("copy");
});
$("share-save").addEventListener("click", () => send("bundleexport", { name: shareName }));
