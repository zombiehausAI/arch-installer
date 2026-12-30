"use strict";
// The Disks page: btrfs filesystems, their disks, and the disks that are free.

let diskState = { filesystems: [], disks: [], drives: [] };
let planned = [];

const ROLES = { system: "System", home: "Home", storage: "Storage", other: "Other" };
const COPIES = { raid1: "two copies of every file", single: "one copy of every file", dup: "two copies on one disk" };

const amount = count => bytes(count) || "0 KB";

const plan = (...args) => change("disks", "diskplan", { args });
const free = () => diskState.disks.filter(d => d.state !== "refused");
const diskName = d => `${d.device} · ${d.size}${d.model ? ` ${d.model}` : ""}${d.serial ? ` · serial ${d.serial}` : ""}`;

function choice(label, options) {
    const select = element("select");
    select.setAttribute("aria-label", label);
    select.append(...options.map(([value, text]) => {
        const option = element("option", text);
        option.value = value;
        return option;
    }));
    return select;
}

function drawMember(fs, member) {
    const gone = member.errors < 0;
    const item = row("",
        element("span", gone ? `Disk ${member.id} is missing` : `${member.device}${member.model ? ` · ${member.model}` : ""}`, "grow"),
        element("span", gone ? "" : `${amount(member.size)}${member.serial ? ` · serial ${member.serial}` : ""}`, "dim"),
        element("span", member.errors > 0 ? `${member.errors} errors: replace this disk` : "", "warning"));
    if (free().length) {
        const into = choice("New disk", free().map(d => [d.device, diskName(d)]));
        item.append(into, button("Replace with", () => plan("replace", member.id, into.value, fs.mount)));
    }
    if (fs.members.length > 1 && !fs.missing) item.append(button("Remove", () => plan("remove", member.device, fs.mount)));
    return item;
}

// The other disks of the filesystem that $device belongs to.
function sharedWith(device) {
    const fs = diskState.filesystems.find(f => f.members.some(m => m.device === device));
    return fs ? fs.members.filter(m => m.device !== device).map(m => m.device) : [];
}

function mountText(mount) {
    return mount.subvolume ? `${mount.target}  (subvolume ${mount.subvolume})` : mount.target;
}

function drawDrive(drive) {
    const part = element("div", "", "drive");
    part.append(element("h3", diskName(drive)));
    const list = element("ul");
    list.append(...drive.parts.length ? drive.parts.map(p => {
        const shared = sharedWith(p.device);
        const what = `${p.device} · ${p.size} ${p.type || "no filesystem"}${p.label ? ` "${p.label}"` : ""}`;
        const item = row("", element("span", shared.length ? `${what} · shares its filesystem with ${shared.join(", ")}` : what, "what"),
            element("span", p.mounts.length ? p.mounts.map(mountText).join("\n") : "not mounted", p.mounts.length ? "mounts" : "mounts dim"));
        return item;
    }) : [row("", element("span", "Nothing on it.", "dim"))]);
    part.append(list);
    return part;
}

// Every subvolume can have files on any of the filesystem's disks, so each lists them all.
function drawSubvolumes(fs) {
    const drives = fs.members.map(m => m.errors < 0 ? `disk ${m.id} (missing)` : m.device).join(", ");
    const part = element("div");
    part.append(element("h3", "Subvolumes"));
    const list = element("ul", "", "subvolumes");
    list.append(...fs.subvolumes.map(v => row("",
        element("span", v.path, "what"), element("span", v.target ? `mounted at ${v.target}` : "", "dim"),
        element("span", `on ${drives}`, "on dim"))));
    part.append(list);
    if (fs.snapshots) part.append(element("p", `${fs.snapshots} snapshot(s) are not listed.`, "dim"));
    return part;
}

function drawFilesystem(fs) {
    const part = element("div", "", "filesystem");
    part.append(element("h2", `${ROLES[fs.role] ?? fs.role} · ${fs.mount}${fs.label ? ` (${fs.label})` : ""}`));
    part.append(element("p", `${amount(fs.used)} used, about ${amount(fs.free)} free · ${COPIES[fs.profile] ?? fs.profile}`));
    if (fs.missing) part.append(element("p", "A disk is missing. Replace it below; until then nothing else can be changed.", "warning"));
    if (fs.progress) part.append(element("p", fs.progress, "dim"));
    const list = element("ul");
    list.append(...fs.members.map(m => drawMember(fs, m)));
    part.append(list);
    const actions = element("p", "", "form");
    actions.append(element("span", fs.scrub, "dim"),
        button("Check for damage", () => change("disks", "diskscrub", { args: [fs.mount, "start"] })));
    if (fs.members.length > 1 && !fs.missing) {
        const mirrored = fs.profile === "raid1";
        actions.append(button(mirrored ? "Keep one copy (more room)" : "Keep two copies", () => plan("mirror", fs.mount, mirrored ? "off" : "on")));
    }
    part.append(actions);
    if (fs.subvolumes.length) part.append(drawSubvolumes(fs));
    return part;
}

function drawSpare(disk) {
    const item = element("li");
    item.append(element("span", diskName(disk), "grow"));
    if (disk.state === "refused") {
        item.append(element("span", disk.text, "dim"));
        return item;
    }
    item.append(element("span", disk.state === "empty" ? "Empty" : `Has: ${disk.text}`, disk.state === "empty" ? "dim" : "warning"));
    // /home is what most people want more room in, so it comes first.
    const targets = diskState.filesystems.filter(f => !f.missing).sort((a, b) => (b.role === "home") - (a.role === "home"));
    const into = choice("Filesystem", targets.map(f => [f.mount, `${ROLES[f.role] ?? f.role} (${f.mount})`]));
    const mirror = element("input");
    mirror.type = "checkbox";
    const label = element("label");
    label.append(mirror, element("span", " two copies"));
    const name = element("input");
    name.type = "text";
    name.maxLength = 32;
    name.placeholder = "name";
    name.setAttribute("aria-label", "Name");
    const named = (request) => {
        const typed = name.value.trim();
        if (!/^[a-z0-9][a-z0-9_-]*$/.test(typed)) {
            $("error").textContent = "A name is small letters, digits, - and _, such as games.";
            return;
        }
        plan(request, disk.device, typed);
    };
    const actions = element("p", "", "form");
    actions.append(element("span", "Add to"), into, label,
        button("Add", () => plan("add", disk.device, into.value, ...(mirror.checked ? ["mirror"] : []))),
        element("span", "or a separate disk"), name, button("Erase and make it", () => named("storage")));
    if (disk.text.startsWith("btrfs")) actions.append(button("Mount, keeping its files", () => named("mount")));
    item.append(actions);
    return item;
}

function drawDisks(result) {
    diskState = result;
    $("disks-status").textContent = !result.task ? "Partitioning and shrinking are left to other tools."
        : result.task.state === "running" ? `Working: ${result.task.text}. Press Refresh to see how far it is.`
            : `The last change did not finish: ${result.task.text}`;
    $("layout").replaceChildren(...result.drives.map(drawDrive));
    $("filesystems").replaceChildren(...result.filesystems.map(drawFilesystem));
    $("spare-disks").replaceChildren(...result.disks.length
        ? result.disks.map(drawSpare)
        : [row("", element("span", "No other disks.", "dim"))]);
}

$("disks-refresh").addEventListener("click", () => change("disks", "disks"));
$("disk-cancel").addEventListener("click", () => { $("disk-plan").hidden = true; });
$("disk-go").addEventListener("click", () => {
    const term = $("disk-code").value.trim();
    if (!term) {
        $("error").textContent = "Type what is asked for above first.";
        return;
    }
    $("disk-plan").hidden = true;
    change("disks", "diskrun", { args: planned, term });
});

Object.assign(screens, {
    disks(result) {
        answered("disks", result.error);
        $("disk-plan").hidden = true;
        drawDisks(result);
    },
    diskplan(result) {
        answered("disks", result.error);
        $("disks-status").textContent = result.plan ? "Nothing has been changed yet." : "Nothing was changed.";
        $("disk-plan").hidden = !result.plan;
        if (!result.plan) return;
        planned = result.args;
        $("disk-what").textContent = result.plan.what;
        const disk = diskState.disks.find(d => d.device === result.plan.device)
            ?? diskState.filesystems.flatMap(f => f.members).find(m => m.device === result.plan.device);
        $("disk-ask").textContent = `To go ahead with ${result.plan.device}${disk?.serial ? ` (serial ${disk.serial})` : ""}, type ${result.plan.hint}:`;
        $("disk-steps").textContent = result.plan.steps.join("\n");
        $("disk-code").value = "";
        $("disk-plan").scrollIntoView?.();
    },
});
