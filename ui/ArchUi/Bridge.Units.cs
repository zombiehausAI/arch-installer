namespace ArchUi;

/// The Timers and Services pages. Your own units are changed as you, with no password; the
/// system's go through arch-pkg, and making a system timer asks for the password every time.
public sealed partial class Bridge
{
    // As last listed: only these can be asked about.
    private List<TimerUnit> timers = [];
    private List<ServiceUnit> services = [];

    /// Asks which program to run, with the system's file dialog.
    public Func<string?>? PickFile { get; set; }

    private async Task<bool> HandleUnitsAsync(Request request)
    {
        var args = request.Args ?? [];
        switch (request.Command)
        {
            case "timers":
                await SendTimersAsync(null);
                break;
            case "services":
                await SendServicesAsync(null);
                break;
            case "serviceset" when Units.ServiceRequest(args, services):
                await SendServicesAsync(await UnitAsync("arch-service", "service", args));
                break;
            case "timerset" when Units.TimerRequest(args, timers):
                await SendTimersAsync(await UnitAsync("arch-timer", "timer", args));
                break;
            case "serviceshow" when args is [var scope, var name] && services.Any(s => s.Scope == scope && s.Name == name):
                await SendShowAsync("services", "arch-service", scope, name);
                break;
            case "timershow" when args is [var scope, var name] && timers.Any(t => t.Scope == scope && t.Name == name):
                await SendShowAsync("timers", "arch-timer", scope, name);
                break;
            case "timerpreview" or "timercreate" when Units.NewTimer(args, request.Term ?? "") is { } made:
                await NewTimerAsync(request.Command == "timercreate", args[0], made);
                break;
            case "timerfile":
                // Before anything is awaited: the dialog belongs to the window's thread.
                if (PickFile?.Invoke() is { } path) Reply("timerfile", new { Path = path });
                break;
            default:
                return false;
        }
        return true;
    }

    private async Task<string?> UnitAsync(string helper, string kind, string[] args)
    {
        var (action, scope, name) = (args[0], args[1], args[2]);
        if (scope == "system") return (await RootAsync(Helper, [kind, action, name])).Error;
        var (code, _, errors) = await Command.RunAsync(helper, action, "--user", name);
        return code == 0 ? null : code is null ? Helpers.Outdated : $"It failed. {errors.Trim()}";
    }

    private async Task NewTimerAsync(bool create, string scope, string[] made)
    {
        if (create && scope == "system")
        {
            var (_, problem) = await RootAsync(AskHelper, ["timer-create", .. made]);
            Reply("timermade", new { Error = problem });
        }
        else
        {
            var (code, output, errors) = await Command.RunAsync("arch-timer", [create ? "create" : "preview", $"--{scope}", .. made]);
            var problem = code == 0 ? null : code is null ? Helpers.Outdated : errors.Trim();
            if (create) Reply("timermade", new { Error = problem });
            // What was asked about goes back, so that an answer to an older form is not used.
            else Reply("timerpreview", new { Text = $"{output}{(code == 0 ? errors : "")}".Trim(), Error = problem });
        }
    }

    private async Task SendTimersAsync(string? problem)
    {
        var (mine, system) = await ListAsync("arch-timer");
        timers = [.. Units.Timers("user", mine.Output), .. Units.Timers("system", system.Output)];
        Reply("timers", new { Timers = timers, Error = problem ?? Unlisted(mine.Code, system.Code) });
    }

    private async Task SendServicesAsync(string? problem)
    {
        var (mine, system) = await ListAsync("arch-service");
        services = [.. Units.Services("user", mine.Output), .. Units.Services("system", system.Output)];
        Reply("services", new { Services = services, Error = problem ?? Unlisted(mine.Code, system.Code) });
    }

    private static async Task<((int? Code, string Output, string Errors) Mine, (int? Code, string Output, string Errors) System)> ListAsync(string helper)
    {
        var mine = Command.RunAsync(helper, "list", "--user");
        var system = Command.RunAsync(helper, "list", "--system");
        return (await mine, await system);
    }

    private static string? Unlisted(int? mine, int? system) =>
        mine is null || system is null ? Helpers.Outdated : mine != 0 || system != 0 ? "The list could not be read." : null;

    private async Task SendShowAsync(string page, string helper, string scope, string name)
    {
        var (code, output, errors) = await Command.RunAsync(helper, "show", $"--{scope}", name);
        Reply("unitshow", new { Page = page, Scope = scope, Name = name, Text = code is null ? Helpers.Outdated : $"{output}{errors}".Trim() });
    }
}
