namespace ArchUi.Packages;

/// One row of the package table. Installed is the installed version, or null.
public sealed record Entry(
    string Name, string? Installed, string Latest, string Repo, long Size, string Description,
    bool Explicit, bool Orphan, bool Upgradable, string Category = "");

/// Every package of the repositories, plus what is installed from elsewhere (the AUR).
public static class Catalog
{
    public static async Task<(List<Entry> Entries, string? Error)> LoadAsync(bool refresh)
    {
        string? error = null;
        if ((refresh || !Directory.Exists(Path.Combine(Repo.Database, "sync"))) && !await Repo.RefreshAsync())
            error = "Could not fetch the package databases; the list may be old.";

        var (_, syncText, _) = await Command.RunAsync("pacman", "-Si", "--dbpath", Repo.Database);
        var (_, localText, _) = await Command.RunAsync("pacman", "-Qi");
        var foreign = await Repo.NamesAsync("-Qqm");
        var orphans = await Repo.NamesAsync("-Qqdt");
        var (_, waiting, _) = await Command.RunAsync("pacman", "-Qu", "--dbpath", Repo.Database);
        var upgrades = Updates.Parse(waiting, "repo").Select(p => p.Name).ToHashSet();

        var aur = new Dictionary<string, AurPackage>();
        try
        {
            aur = (await Aur.InfoAsync(foreign)).ToDictionary(p => p.Name);
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or System.Text.Json.JsonException)
        {
            error = "The AUR could not be reached.";
        }
        foreach (var (name, package) in aur)
        {
            var (_, have, _) = await Command.RunAsync("pacman", "-Q", "--", name);
            var words = have.Split(' ', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
            if (words.Length == 2 && (await Command.RunAsync("vercmp", package.Version, words[1])).Output.Trim() == "1")
                upgrades.Add(name);
        }
        var categories = Categories.Load();
        var rows = Build(PacmanText.Blocks(syncText), PacmanText.Blocks(localText), orphans, upgrades, aur);
        return ([.. rows.Select(r => r with { Category = categories.GetValueOrDefault(r.Name, "") })], error);
    }

    /// Joins the repository and the installed packages ("pacman -Si" and "-Qi" blocks).
    public static List<Entry> Build(
        IEnumerable<Dictionary<string, string>> sync, IEnumerable<Dictionary<string, string>> local,
        ISet<string> orphans, ISet<string> upgrades, IReadOnlyDictionary<string, AurPackage> aur)
    {
        var installed = local.Where(b => b.ContainsKey("Name")).ToDictionary(b => b["Name"]);
        var entries = new Dictionary<string, Entry>();
        foreach (var block in sync)
        {
            // A name can be in two repositories; the first one listed in pacman.conf wins.
            if (!block.TryGetValue("Name", out var name) || entries.ContainsKey(name)) continue;
            installed.TryGetValue(name, out var have);
            entries[name] = new Entry(name, have?.GetValueOrDefault("Version"), block.GetValueOrDefault("Version", ""),
                block.GetValueOrDefault("Repository", ""), PacmanText.Bytes(block.GetValueOrDefault("Installed Size")),
                block.GetValueOrDefault("Description", ""), Explicit(have), orphans.Contains(name), upgrades.Contains(name));
        }
        foreach (var (name, have) in installed)
        {
            if (entries.ContainsKey(name)) continue;
            var version = have.GetValueOrDefault("Version", "");
            var known = aur.GetValueOrDefault(name);
            entries[name] = new Entry(name, version, known?.Version ?? version, known is null ? "local" : "AUR",
                PacmanText.Bytes(have.GetValueOrDefault("Installed Size")), have.GetValueOrDefault("Description", ""),
                Explicit(have), orphans.Contains(name), upgrades.Contains(name));
        }
        return [.. entries.Values.OrderBy(e => e.Name, StringComparer.Ordinal)];
    }

    private static bool Explicit(Dictionary<string, string>? block) =>
        block?.GetValueOrDefault("Install Reason")?.StartsWith("Explicitly", StringComparison.Ordinal) == true;
}
