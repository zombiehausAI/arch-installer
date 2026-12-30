"use strict";
// Removing apps and adding or removing desktops: a review, then the progress, in the window.
// Installing apps goes through the Packages screen, like any package.

let taskRunning = false;
let taskFrom = "";

function openTask(from, extra) {
    taskFrom = from;
    $("task-restart").hidden = true;
    // This screen scrolls like the others, unlike the package screen it was opened from.
    document.body.classList.toggle("wide", false);
    for (const section of document.querySelectorAll("section")) section.hidden = section.id !== "task";
    $("task-title").textContent = "Review changes";
    $("task-status").textContent = "Working out what would change...";
    $("task-news").replaceChildren();
    $("task-text").textContent = "";
    $("task-log").hidden = true;
    $("task-log").textContent = "";
    $("task-run").disabled = true;
    $("task-back").disabled = false;
    send("task", extra);
}

// Back to the package screen; its bundles are looked up again, as they may have changed.
function closeTask() {
    if (taskFrom === "tools") {
        // Looked up again: the versions may have changed.
        loaded.delete("updates");
        document.querySelector('nav button[data-screen="updates"]').click();
        return;
    }
    if (taskFrom === "channel") {
        document.querySelector('nav button[data-screen="settings"]').click();
        return;
    }
    send("bundles");
    document.querySelector('nav button[data-screen="packages"]').click();
}

Object.assign(screens, {
    task(result) {
        $("task-title").textContent = result.title;
        $("task-status").textContent = result.ready ? "Read what it will do. You are asked for your password." : "This cannot be done.";
        $("task-news").replaceChildren(...result.news.map(n =>
            row("", element("span", n.date, "dim"), element("span", n.title, "grow"))));
        $("task-text").textContent = result.text;
        $("task-run").disabled = !result.ready;
    },

    tasklog(result) {
        const log = $("task-log");
        log.hidden = false;
        log.textContent += `${result.line}\n`;
        log.scrollTop = log.scrollHeight;
    },

    taskdone(result) {
        taskRunning = false;
        $("task-back").disabled = false;
        $("task-status").textContent = result.error ? `${result.error} See the log below.`
            : result.restart ? "Done. Restart Arch Control to use the new version." : "Done.";
        $("task-restart").hidden = !result.restart;
        // The package table, if it was read, is out of date now.
        if (byName.size && !loading) loadCatalog(false);
    },

    // What the chosen apps need goes to the Packages screen's review.
    apppackages(result) {
        if (result.error) {
            $("error").textContent = result.error;
            return;
        }
        reviewApps(result.apps, result.packages);
    },
});

$("task-back").addEventListener("click", closeTask);
$("task-restart").addEventListener("click", () => send("restart"));
$("task-run").addEventListener("click", () => {
    taskRunning = true;
    $("task-run").disabled = true;
    $("task-back").disabled = true;
    $("task-status").textContent = "Working. Do not turn the computer off.";
    send("runtask");
});
// Nothing else can be looked at while the system is being changed.
document.querySelector("nav").addEventListener("click", e => { if (taskRunning) e.stopPropagation(); }, true);
