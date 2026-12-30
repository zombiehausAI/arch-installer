"use strict";
// The Portable drive screen. The installer decides which drive may be erased; this only asks.

let drives = [];
let driveBundles = [];
let drive = null;

const repairing = () => $("mode-repair").checked;

function drawMode() {
    const repair = repairing();
    $("mode-text").textContent = repair
        ? "Puts a new system on the drive and keeps /home, the computer name, the timezone and saved networks."
        : "Everything on the drive is erased.";
    $("p-user-note").textContent = repair ? "Only needed if the drive has several users." : "";
    $("p-names").hidden = repair;
    $("p-network-row").hidden = repair;
    $("p-old-row").hidden = !repair;
    $("p-backup-row").hidden = repair || !drive?.linux;
    $("p-go").textContent = repair ? "Repair the drive" : "Erase and make the drive";
}

function chooseDrive(chosen) {
    drive = chosen;
    $("drive-form").hidden = false;
    $("mode-repair-row").hidden = !drive.made;
    $("mode-repair").checked = drive.made;
    $("mode-build").checked = !drive.made;
    // Never carried from one drive to another.
    $("p-serial").value = "";
    $("p-backup").value = "";
    drawMode();
    drawDrives();
}

function drawDrives() {
    $("drive-list").replaceChildren(...drives.map(d => {
        const usable = d.why === "ok";
        const item = row(drive?.device === d.device ? "selected" : "", element("span", `${d.model || "Drive"} (${d.size})`, "name"),
            element("span", `serial ${d.serial}`, "dim"),
            element("span", usable ? (d.made ? "portable Arch drive" : "") : `cannot be used: ${d.why}`, "grow dim"));
        if (usable) {
            const pick = button(drive?.device === d.device ? "Chosen" : "Choose", () => chooseDrive(d));
            item.append(pick);
        }
        return item;
    }));
}

function drawBundle() {
    const chosen = driveBundles.find(b => b.name === $("p-bundle").value);
    $("p-bundle-note").textContent = chosen ? `${chosen.count} packages, installed last` : "";
    $("p-aur-row").hidden = !chosen?.aur.length;
    $("p-aur-text").textContent = chosen?.aur.length
        ? `Build its AUR packages too, without reading their build files: ${chosen.aur.join(", ")}` : "";
    // A yes is for one bundle only.
    $("p-aur").checked = false;
}

function makeDrive() {
    const password = $("p-pass").value;
    if (!password || password !== $("p-pass2").value) {
        $("error").textContent = "The password is empty, or the two do not match.";
        return;
    }
    const tick = id => $(id).checked ? "yes" : "no";
    const answers = {
        mode: repairing() ? "repair" : "build", disk: drive.device, portable_serial: $("p-serial").value.trim(),
        username: $("p-user").value.trim(), desktop: $("p-desktop").value, install_ui: tick("p-ui"), home_snapshots: tick("p-homesnap"),
    };
    const bundle = $("p-bundle").value;
    if (bundle) Object.assign(answers, { bundle, bundle_aur: tick("p-aur") });
    if (repairing()) {
        answers.remove_old = tick("p-old");
    } else {
        Object.assign(answers, { hostname: $("p-host").value.trim(), timezone: $("p-zone").value.trim(), copy_network: tick("p-network") });
        if (drive.linux) {
            answers.backup = $("p-backup").value;
            if (answers.backup === "yes") answers.backup_folder = $("p-folder").value.trim();
        }
    }
    $("portable-log").hidden = false;
    $("portable-log").textContent = "";
    change("portable", "portablerun", { args: Object.entries(answers).map(([k, v]) => `${k}=${v}`), term: password });
    $("portable-status").textContent = "Working. This takes a while. Leave the drive plugged in.";
    // The log stays readable while the rest is locked.
    $("portable").inert = false;
    $("drive-form").hidden = true;
    $("drives-refresh").disabled = true;
}

$("drives-refresh").addEventListener("click", () => {
    drive = null;
    $("drive-form").hidden = true;
    change("portable", "portable");
});
$("mode-build").addEventListener("change", drawMode);
$("mode-repair").addEventListener("change", drawMode);
$("p-go").addEventListener("click", makeDrive);
$("p-bundle").addEventListener("change", drawBundle);

Object.assign(screens, {
    portable(result) {
        answered("portable", result.error);
        drives = result.drives;
        driveBundles = result.bundles ?? [];
        $("p-bundle").replaceChildren(...[{ name: "" }, ...driveBundles].map(b => {
            const option = element("option", b.name || "none");
            option.value = b.name;
            return option;
        }));
        $("p-bundle").value = "";
        drawBundle();
        drive = null;
        $("drive-form").hidden = true;
        if (!$("p-zone").value) $("p-zone").value = result.timezone;
        $("portable-status").textContent = drives.some(d => d.why === "ok")
            ? "Choose the drive." : "No drive can be used. Plug one in, unmount it if the desktop opened it, and look again.";
        drawDrives();
    },

    portablelog(result) {
        const log = $("portable-log");
        log.textContent += `${result.line}\n`;
        log.scrollTop = log.scrollHeight;
    },

    portabledone(result) {
        answered("portable", result.error);
        $("drives-refresh").disabled = false;
        $("p-pass").value = "";
        $("p-pass2").value = "";
        $("p-serial").value = "";
        $("portable-status").textContent = result.error ?? "Done. The drive can be unplugged. Start a PC from it with its boot menu key.";
    },
});
