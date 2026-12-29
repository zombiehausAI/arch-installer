using ArchUi.Packages;

namespace ArchUi;

public sealed record CuratedApp(string Name, string Category, bool Installed, bool Default, bool Removed, bool Locked,
    List<BundlePackage> Packages);

public sealed record CuratedDesktop(string Name, bool Installed, bool Current, List<BundlePackage> Packages);

public sealed record BundleReport(List<CuratedApp> Apps, List<CuratedDesktop> Desktops, List<Bundle> Mine, string? Error);

/// Everything the package screen shows as a bundle: our apps and desktops, and the user's own.
public static class Curated
{
    public static async Task<(BundleReport Report, List<App> Apps, List<Desktop> Desktops)> LoadAsync(Bundles bundles)
    {
        if (!Helpers.Has("arch-apps", "--contents") || !Helpers.Has("arch-desktop", "arch-desktop contents"))
            return (new BundleReport([], [], bundles.List(), Helpers.Outdated), [], []);
        var apps = await ArchUi.Apps.ListAsync();
        var desktops = await ArchUi.Desktops.ListAsync();
        var appPackages = ParseApps((await Command.RunAsync("arch-apps", "--contents")).Output);
        var desktopPackages = ParseDesktops((await Command.RunAsync("arch-desktop", "contents")).Output);
        var curated = apps.Apps.Select(a => new CuratedApp(a.Name, a.Category, a.Installed, a.Default, a.Removed, a.Locked,
            appPackages.GetValueOrDefault(a.Name) ?? [])).ToList();
        var known = desktops.Desktops.Select(d => new CuratedDesktop(d.Name, d.Installed, d.Current,
            desktopPackages.GetValueOrDefault(d.Name) ?? [])).ToList();
        var mine = await WithRemovableAsync(bundles.List(), curated, known);
        return (new BundleReport(curated, known, mine, apps.Error ?? desktops.Error), apps.Apps, desktops.Desktops);
    }

    /// "arch-apps --contents": name, repository packages and AUR packages, tab separated.
    public static Dictionary<string, List<BundlePackage>> ParseApps(string output) =>
        output.Split('\n').Select(l => l.Split('\t')).Where(f => f.Length == 3)
            .ToDictionary(f => f[0], f => Names(f[1], false).Concat(Names(f[2], true)).ToList());

    /// "arch-desktop contents": name and packages, tab separated.
    public static Dictionary<string, List<BundlePackage>> ParseDesktops(string output) =>
        output.Split('\n').Select(l => l.Split('\t')).Where(f => f.Length == 2)
            .ToDictionary(f => f[0], f => Names(f[1], false).ToList());

    private static IEnumerable<BundlePackage> Names(string words, bool aur) =>
        words.Split(' ', StringSplitOptions.RemoveEmptyEntries).Where(PacmanText.IsName).Select(n => new BundlePackage(n, aur));

    public static async Task<HashSet<string>> InstalledAsync() => await Repo.NamesAsync("-Qq");

    private static async Task<List<Bundle>> WithRemovableAsync(List<Bundle> mine, List<CuratedApp> apps, List<CuratedDesktop> desktops)
    {
        if (mine.Count == 0) return mine;
        var installed = await InstalledAsync();
        var ours = mine.SelectMany(b => b.Installed).Where(installed.Contains).Distinct().ToList();
        var requiredBy = new Dictionary<string, List<string>>();
        if (ours.Count > 0)
        {
            var (_, output, _) = await Command.RunAsync("pacman", ["-Qi", "--", .. ours]);
            foreach (var block in PacmanText.Blocks(output).Where(b => b.ContainsKey("Name")))
            {
                requiredBy[block["Name"]] = [.. (block.GetValueOrDefault("Required By") ?? "")
                    .Split([' ', '\n'], StringSplitOptions.RemoveEmptyEntries).Where(w => w != "None")];
            }
        }
        var elsewhere = apps.Where(a => a.Installed).SelectMany(a => a.Packages)
            .Concat(desktops.Where(d => d.Installed).SelectMany(d => d.Packages)).Select(p => p.Name).ToHashSet();
        return [.. mine.Select(bundle =>
        {
            var used = elsewhere.Concat(mine.Where(o => o.Name != bundle.Name).SelectMany(o => o.Packages).Select(p => p.Name)).ToHashSet();
            return bundle with { Removable = Bundles.Removable(bundle.Installed.Where(installed.Contains), used, requiredBy) };
        })];
    }
}
