namespace ArchUi;

/// The Disks page. Looking, checking and previewing go through arch-pkg; a change goes through
/// arch-pkg-ask, which asks for the password every time. arch-disks checks everything again.
public sealed partial class Bridge
{
    // As last listed: only these disks and filesystems can be asked about.
    private DiskState disks = new([], [], null, []);

    private async Task<bool> HandleDisksAsync(Request request)
    {
        var args = request.Args ?? [];
        switch (request.Command)
        {
            case "disks":
                await SendDisksAsync(null);
                break;
            case "diskscrub" when args is [var at, "start" or "cancel"] && disks.Filesystems.Any(f => f.Mount == at):
                var (_, failed) = await RootAsync(Helper, ["disks", "scrub", .. args]);
                await SendDisksAsync(failed);
                break;
            case "diskplan" when Disks.Known(disks, args):
                var (printed, problem) = await RootAsync(Helper, ["disks", "plan", .. args]);
                var plan = problem is null ? Disks.Plan(printed) : null;
                Reply("diskplan", new { Plan = plan, Args = args, Error = problem ?? (plan is null ? Helpers.Outdated : null) });
                break;
            case "diskrun" when Disks.Known(disks, args) && request.Term is { Length: > 0 and < 20 } code:
                var (_, refused) = await RootAsync(AskHelper, ["disks", .. args, "--confirm", code]);
                await SendDisksAsync(refused);
                break;
            default:
                return false;
        }
        return true;
    }

    private async Task SendDisksAsync(string? problem)
    {
        var (output, failed) = await RootAsync(Helper, ["disks", "show"]);
        // Nothing to show after a failure: what was there stays.
        if (failed is null) disks = Disks.Parse(output);
        Reply("disks", new { disks.Filesystems, disks.Disks, disks.Task, disks.Drives, Error = problem ?? failed });
    }
}
