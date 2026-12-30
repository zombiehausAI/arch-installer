"use strict";
// The Services page: what runs in the background, and whether it starts by itself.

let allServices = [];
let pickedService = null; // "scope name"

const serviceKey = s => `${s.scope} ${s.name}`;

// Stopping one of these can end the session or the network, so it takes a second press.
const CRITICAL = {
    system: /^(display-manager|sddm|gdm|lightdm|greetd|plasmalogin|cosmic-greeter|ly|dbus|dbus-broker|polkit|NetworkManager|sshd|systemd-.+|user@\d+|getty@.+)\.service$/,
    user: /^(dbus|dbus-broker|pipewire|wireplumber|plasma-plasmashell|plasma-kwin_wayland)\.service$/,
};

function serviceButton(service, action, text) {
    const run = () => change("services", "serviceset", { args: [action, service.scope, service.name] });
    if (CRITICAL[service.scope].test(service.name) && ["stop", "restart", "disable"].includes(action)) {
        return sure(button(text), "This can end your session. Press again", run);
    }
    return button(text, run);
}

function serviceActions(s) {
    const running = s.state === "active" || s.state === "activating" || s.state === "reloading";
    const made = running ? [serviceButton(s, "restart", "Restart"), serviceButton(s, "stop", "Stop")]
        : [serviceButton(s, "start", "Start")];
    if (s.enabled === "disabled") made.push(serviceButton(s, "enable", "Start automatically"));
    else if (s.enabled.startsWith("enabled")) made.push(serviceButton(s, "disable", "Don't start automatically"));
    return made;
}

function pickService(s) {
    pickedService = serviceKey(s);
    drawServices();
    send("serviceshow", { args: [s.scope, s.name] });
}

function drawServices() {
    const scope = $("service-scope").value;
    const which = $("service-filter").value;
    const term = $("service-term").value.trim().toLowerCase();
    const shown = allServices.filter(s => s.scope === scope
        && (which === "all" || (which === "enabled" ? s.enabled.startsWith("enabled") : s.state === which))
        && (!term || `${s.name} ${s.description}`.toLowerCase().includes(term)));
    $("service-list").replaceChildren(...shown.length ? shown.map(s => {
        const item = row(s.state, element("span", s.name.replace(/\.service$/, ""), "name"), element("span", s.description, "grow dim"),
            element("span", s.state === "active" ? s.detail : s.state, "state"));
        item.title = s.name;
        item.tabIndex = 0;
        if (serviceKey(s) === pickedService) item.classList.add("selected");
        item.addEventListener("click", () => pickService(s));
        item.addEventListener("keydown", e => { if (e.key === "Enter") pickService(s); });
        return item;
    }) : [row("", element("span", "No service matches.", "dim"))]);

    const picked = allServices.find(s => serviceKey(s) === pickedService && s.scope === scope);
    $("service-picked").textContent = picked
        ? `${picked.name}: ${picked.state}${picked.enabled ? `, ${picked.enabled}` : ""}` : "Select a service.";
    $("service-actions").replaceChildren(...picked ? serviceActions(picked) : []);
    if (!picked) $("service-text").hidden = true;
}

$("services-refresh").addEventListener("click", () => change("services", "services"));
for (const id of ["service-scope", "service-filter"]) $(id).addEventListener("change", drawServices);
$("service-term").addEventListener("input", drawServices);

screens.services = result => {
    answered("services", result.error);
    allServices = result.services;
    $("services-status").textContent = "Your own services need no password; the system's do.";
    drawServices();
    // What was open shows its new state and log.
    const picked = allServices.find(s => serviceKey(s) === pickedService);
    if (picked) send("serviceshow", { args: [picked.scope, picked.name] });
    // send() clears the message, and a failure has to stay.
    if (result.error) $("error").textContent = result.error;
};

screens.unitshow = result => {
    const services = result.page === "services";
    if (`${result.scope} ${result.name}` !== (services ? pickedService : pickedTimer)) return;
    const text = $(services ? "service-text" : "timer-text");
    text.hidden = false;
    text.textContent = result.text;
};
