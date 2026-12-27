namespace ArchUi.Packages;

/// Looking things up: the private databases and the details of a package. Nothing here needs root.
public static class Repo
{
    /// A private copy of the package databases, so that looking never touches the system's.
    public static string Database => Path.Combine(Cache, "db");

    public static string Cache => Path.Combine(
        Environment.GetEnvironmentVariable("XDG_CACHE_HOME") is { Length: > 0 } cache
            ? cache
            : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".cache"),
        "arch-ui");

    /// Brings the private databases up to date, as checkupdates does for its count.
    public static async Task<bool> RefreshAsync()
    {
        Directory.CreateDirectory(Cache);
        Environment.SetEnvironmentVariable("CHECKUPDATES_DB", Database);
        var (code, _, _) = await Command.RunAsync("checkupdates", "--nocolor");
        return code is 0 or 2;
    }

    public static async Task<HashSet<string>> NamesAsync(params string[] query)
    {
        var (_, output, _) = await Command.RunAsync("pacman", query);
        return [.. Command.Lines(output)];
    }

    public static async Task<Details?> DetailsAsync(string name, bool aur)
    {
        if (!PacmanText.IsName(name)) return null;
        if (aur) return await AurAsync(name);
        var (local, installedText, _) = await Command.RunAsync("pacman", "-Qi", "--", name);
        var installed = local == 0;
        var fields = installed ? PacmanText.Info(installedText) : [];
        if (!installed)
        {
            var (_, output, _) = await Command.RunAsync("pacman", "-Si", "--dbpath", Database, "--", name);
            fields = PacmanText.Info(output);
        }
        if (fields.Count == 0) return null;
        var optional = (fields.FirstOrDefault(f => f.Name == "Optional Deps")?.Value ?? "")
            .Split('\n').Select(PacmanText.Bare).Where(n => n != "None" && PacmanText.IsName(n)).ToList();
        var files = installed ? Command.Lines((await Command.RunAsync("pacman", "-Qlq", "--", name)).Output)
            .Where(f => !f.EndsWith('/')).ToList() : [];
        return new Details(name, "repo", installed, fields, optional, files);
    }

    private static async Task<Details?> AurAsync(string name)
    {
        if ((await Aur.InfoAsync([name])).FirstOrDefault() is not { } package) return null;
        List<RecipeFile> recipe = [];
        ILookup<string, string>? info = null;
        try
        {
            var (files, srcInfo) = await Recipes.LookAsync(package.PackageBase);
            recipe = files;
            info = AurDetails.SrcInfo(srcInfo);
        }
        catch (Exception e) when (e is InvalidOperationException or IOException or UnauthorizedAccessException)
        {
            // Shown without the recipe, with a warning that says so.
        }
        var (local, installedText, _) = await Command.RunAsync("pacman", "-Qi", "--", name);
        var installed = local == 0;
        var fields = AurDetails.Fields(package, info);
        if (installed) fields.AddRange(PacmanText.Info(installedText).Where(f => f.Name is "Required By" or "Installed Size"));
        var optional = (package.OptDepends ?? []).Select(PacmanText.Bare).Where(PacmanText.IsName).ToList();
        var owned = installed ? Command.Lines((await Command.RunAsync("pacman", "-Qlq", "--", name)).Output)
            .Where(f => !f.EndsWith('/')).ToList() : [];
        return new Details(name, "AUR", installed, fields, optional, owned)
        {
            Warnings = AurDetails.Warnings(package, info, DateTimeOffset.UtcNow),
            Recipe = recipe,
            Links = AurDetails.Links(package),
        };
    }
}
