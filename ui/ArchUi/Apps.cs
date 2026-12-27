namespace ArchUi;

public sealed record App(string Name, bool Installed, bool Default, bool Removed, bool Locked, string Category);

public sealed record AppReport(List<App> Apps, string? Error);

/// A package an application still needs.
public sealed record Needed(string Name, bool Aur);

/// The applications arch-apps knows, from "arch-apps --status".
public static class Apps
{
    public static async Task<AppReport> ListAsync()
    {
        var (code, output, errors) = await Command.RunAsync("arch-apps", "--status");
        var apps = Parse(output);
        return code == 0 && apps.Count > 0
            ? new AppReport(apps, null)
            : new AppReport([], $"Could not list the applications. {errors.Trim()}");
    }

    public static List<App> Parse(string output) =>
        [.. Command.Lines(output)
            .Select(l => l.Split('\t'))
            .Where(f => f.Length == 6)
            .Select(f => new App(f[0], f[1] == "yes", f[2] == "yes", f[3] == "yes", f[4] == "yes", f[5]))];

    /// "repo NAME" and "aur NAME" lines of "arch-apps --packages".
    public static List<Needed> ParsePackages(string output) =>
        [.. Command.Lines(output)
            .Select(l => l.Split(' '))
            .Where(w => w.Length == 2 && w[0] is "repo" or "aur" && Packages.PacmanText.IsName(w[1]))
            .Select(w => new Needed(w[1], w[0] == "aur"))];

    /// Only names that arch-apps listed and that are not installed may be asked for.
    public static string[] Installable(IEnumerable<string> asked, IEnumerable<App> known) =>
        [.. known.Where(a => !a.Installed).Select(a => a.Name).Intersect(asked)];

    public static string[] Removable(IEnumerable<string> asked, IEnumerable<App> known) =>
        [.. known.Where(a => a.Installed && !a.Locked).Select(a => a.Name).Intersect(asked)];
}
