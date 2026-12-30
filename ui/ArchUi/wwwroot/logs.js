"use strict";
// The Logs page.

const readLog = () => {
    $("logs-status").textContent = "Reading…";
    send("logs", { name: $("log-name").value });
};

$("log-name").addEventListener("change", readLog);
$("logs-refresh").addEventListener("click", readLog);
$("log-copy").addEventListener("click", () => {
    $("log-text").select();
    document.execCommand("copy");
    $("logs-status").textContent = "Copied.";
});
$("log-save").addEventListener("click", () => send("logsave"));

screens.logs = result => {
    $("log-name").value = result.name;
    $("log-text").value = result.text;
    $("logs-status").textContent = result.error || (result.text ? "The newest lines are at the end." : "Nothing is logged here.");
    $("log-copy").disabled = !result.text;
    $("log-save").disabled = !result.text;
    $("log-text").scrollTop = $("log-text").scrollHeight;
};
