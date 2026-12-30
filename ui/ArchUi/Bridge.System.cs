using System.Text;
using ArchUi.Packages;

namespace ArchUi;

/// The Firewall, Devices and Settings pages, and whether the password is still remembered.
/// Every change is one fixed request to arch-pkg; the helper commands check it again.
public sealed partial class Bridge
{
    private const string Helper = "/usr/local/sbin/arch-pkg";
    private const string AskHelper = "/usr/local/sbin/arch-pkg-ask";
    private const string Countries = "/usr/share/zoneinfo/iso3166.tab";

    // As last listed: only these rules, files and devices can be asked about.
    private FirewallState firewall = new("", "", [], []);
    private DeviceState devices = new([], []);
    private List<Drive> drives = [];

    private async Task<bool> HandleSystemAsync(Request request)
    {
        var args = request.Args ?? [];
        switch (request.Command)
        {
            case "settings":
                await SendSettingsAsync(null);
                break;
            case "set" when args is ["mirrors" or "cache" or "snapshots" or "multilib" or "aur", ..]:
                var (done, problem) = await RootAsync(Helper, ["settings", .. args]);
                // What the command said last, so that "nothing to do" is not silent.
                var said = Command.Lines(done).LastOrDefault()?.TrimStart('=', '>', ' ');
                await SendSettingsAsync(problem, problem is null ? $"Done. {said}".TrimEnd() : null);
                // The waiting AUR updates come or go with the setting.
                if (args[0] == "aur" && problem is null && File.Exists("/usr/local/bin/arch-check-updates"))
                    _ = Command.RunAsync("arch-check-updates");
                break;
            case "firewall":
                await SendFirewallAsync(Helper, ["firewall", "show"]);
                break;
            case "firewallset" when args is ["off"]:
                await SendFirewallAsync(AskHelper, ["firewall-off"]);
                break;
            case "firewallset" when args is ["on"] or ["open" or "service", ..]:
                await SendFirewallAsync(Helper, ["firewall", .. args]);
                break;
            case "firewallset" when args is ["close", _, ..] && args.Skip(1).All(a => firewall.Rules.Any(r => r.Text == a)):
                await SendFirewallAsync(Helper, ["firewall", .. args]);
                break;
            case "devices":
                var (code, listed, errors) = await Command.RunAsync("arch-udev", "show");
                SendDevices(listed, code == 0 ? null : code is null ? Helpers.Outdated : errors.Trim());
                break;
            case "deviceset" when args is ["add", "access" or "nowake" or "nosleep", var id] && devices.Devices.Any(d => d.Id == id):
                await ChangeDevicesAsync(Helper, ["udev", .. args]);
                break;
            case "deviceset" when args is ["remove", var file] && devices.Rules.Any(r => r.File == file):
                await ChangeDevicesAsync(Helper, ["udev", .. args]);
                break;
            case "devicerule" when request.Name is { } name && request.Term is { Length: > 0 and < 32_000 } text:
                await ChangeDevicesAsync(AskHelper, ["udev-import", name, Convert.ToBase64String(Encoding.UTF8.GetBytes(text))]);
                break;
            case "rulefile" when devices.Rules.Any(r => r.File == request.Name):
                Reply("rulefile", new { request.Name, Text = await File.ReadAllTextAsync(Path.Combine("/etc/udev/rules.d", request.Name!)) });
                break;
            case "portable":
                await SendDrivesAsync();
                break;
            case "portablerun" when request.Term is { Length: > 0 } password:
                await MakeDriveAsync(args, password);
                break;
            case "font":
                await SendFontAsync();
                break;
            // [] follows the desktop; [family, size] is the user's own.
            case "fontsave" when args is [] || (args is [var family, _] && (await Fonts.FamiliesAsync()).Contains(family)):
                Fonts.Save(args is [var picked, _] ? picked : "", args is [_, var points] ? points : "");
                await SendFontAsync();
                break;
            case "lockstate":
                await SendLockAsync();
                break;
            case "lock":
                await Command.RunAsync("pkcheck", "--revoke-temp");
                await SendLockAsync();
                break;
            default:
                return false;
        }
        return true;
    }

    /// Runs a root helper. The window stays open until it is done.
    private async Task<(string Output, string? Error)> RootAsync(string helper, string[] arguments)
    {
        var output = "";
        var failure = await ChangeAsync(async () =>
        {
            if (!File.Exists(helper)) return Helpers.Outdated;
            var (code, printed, errors) = await Command.RunAsync("pkexec", [helper, .. arguments]);
            output = printed;
            // pkexec: 126 is a dismissed password box, 127 is not authorized.
            if (code is 126 or 127) return "Your password was not given, so nothing was done.";
            if (code == 0) return null;
            // arch-pkg puts what went wrong in with the output.
            var said = Command.Lines($"{printed}\n{errors}").Where(l => !l.Contains('\t')).TakeLast(4);
            return $"It failed. {string.Join(' ', said)}";
        });
        await SendLockAsync();
        return (output, failure);
    }

    private async Task SendSettingsAsync(string? problem, string? message = null)
    {
        var (code, output, _) = await Command.RunAsync("arch-settings", "show");
        if (code != 0)
        {
            Reply("settings", new { Error = problem ?? Helpers.Outdated });
            return;
        }
        var (values, servers) = SystemData.Settings(output);
        var channel = Helpers.Has("arch-channel", "development") ? (await Command.RunAsync("arch-channel")).Output.Trim() : "";
        Reply("settings", new
        {
            Values = values,
            Servers = servers,
            Every = await Updates.EveryAsync(null),
            Channel = channel,
            Countries = File.Exists(Countries) ? SystemData.Countries(File.ReadLines(Countries)) : [],
            Error = problem,
            Message = message,
        });
    }

    private async Task SendFirewallAsync(string helper, string[] arguments)
    {
        var (output, problem) = await RootAsync(helper, arguments);
        var read = SystemData.Firewall(output);
        // Nothing to show after a failure: what was there stays.
        if (read.State.Length > 0) firewall = read;
        Reply("firewall", new { firewall.State, firewall.Other, firewall.Rules, firewall.Services, Error = problem });
    }

    private async Task ChangeDevicesAsync(string helper, string[] arguments)
    {
        var (output, problem) = await RootAsync(helper, arguments);
        if (problem is not null)
        {
            (_, output, _) = await Command.RunAsync("arch-udev", "show");
        }
        SendDevices(output, problem);
    }

    private void SendDevices(string output, string? problem)
    {
        devices = SystemData.Devices(output);
        Reply("devices", new { devices.Devices, devices.Rules, Error = problem });
    }

    private async Task SendDrivesAsync()
    {
        var (output, problem) = await RootAsync(Helper, ["portable-list"]);
        drives = Portable.Parse(output);
        var (_, zone, _) = await Command.RunAsync("timedatectl", "show", "-p", "Timezone", "--value");
        var mine = bundles.List().Where(b => b.Packages.Count > 0)
            .Select(b => new { b.Name, b.Packages.Count, Aur = b.Packages.Where(p => p.Aur).Select(p => p.Name) });
        Reply("portable", new { Drives = drives, Timezone = zone.Trim(), Bundles = mine, Error = problem });
    }

    // The password goes to openssl and its hash to the helper on standard input, never as an
    // argument that others could see.
    private async Task MakeDriveAsync(string[] answers, string password)
    {
        var hashed = new List<string>();
        await Applier.PipeAsync(hashed.Add, password, "openssl", "passwd", "-6", "-stdin");
        var (lines, problem) = Portable.Request(answers, hashed.LastOrDefault() ?? "", drives, bundles.Find);
        const string helper = "/usr/local/sbin/arch-portable-helper";
        if (lines is null || !File.Exists(helper))
        {
            Reply("portabledone", new { Error = problem ?? Helpers.Outdated });
            return;
        }
        var failure = await ChangeAsync(async () =>
            await Applier.PipeAsync(line => Reply("portablelog", new { Line = line }), lines, "pkexec", helper)
                ? null : "It did not finish. The log says why; it is also in /var/log/arch-portable.log.");
        Reply("portabledone", new { Error = failure });
    }

    private async Task SendFontAsync()
    {
        var desktop = await Fonts.DesktopAsync();
        var chosen = Fonts.Load();
        Reply("font", new { Font = chosen ?? desktop, Follow = chosen is null, Desktop = desktop, Families = await Fonts.FamiliesAsync() });
    }

    // polkit remembers a password for a few minutes; this says whether it still does.
    private async Task SendLockAsync()
    {
        var (code, output, _) = await Command.RunAsync("pkcheck", "--list-temp");
        Reply("lockstate", new { Unlocked = code == 0 && output.Contains("local.arch-control.pkg", StringComparison.Ordinal) });
    }
}
