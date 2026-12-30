namespace ArchUi.Packages;

/// Works out what "Apply" would do, without doing it. pacman resolves the repo dependencies;
/// only the chain of AUR recipes is followed here.
public static class Planner
{
    public sealed record AurNeed(AurPackage Package, bool AsDependency);

    /// Follows the dependencies of the wanted AUR packages. Returns the AUR packages in build
    /// order (what is needed comes first) and the repo names they need. isInstalled and isRepo
    /// answer for this system; aurInfo looks names up in the AUR.
    public static async Task<(List<AurNeed> Aur, List<string> Repo)> ResolveAsync(
        IReadOnlyList<string> wanted,
        Func<string, Task<bool>> isInstalled,
        Func<string, Task<bool>> isRepo,
        Func<IEnumerable<string>, Task<List<AurPackage>>> aurInfo)
    {
        var order = new List<AurNeed>();
        var repo = new List<string>();
        var seen = new HashSet<string>();

        async Task Visit(string name, bool dependency)
        {
            if (!seen.Add(name)) return;
            var package = (await aurInfo([name])).FirstOrDefault()
                ?? throw new InvalidOperationException(
                    $"{name} is in neither the repositories nor the AUR under that name. Install with paru in a terminal.");
            var needs = (package.Depends ?? []).Concat(package.MakeDepends ?? []).Concat(package.CheckDepends ?? []);
            foreach (var need in needs)
            {
                var bare = PacmanText.Bare(need);
                if (!PacmanText.IsName(bare)) throw new InvalidOperationException($"Unexpected dependency: {need}");
                if (await isInstalled(need)) continue;
                if (await isRepo(bare)) { if (!repo.Contains(bare)) repo.Add(bare); }
                else await Visit(bare, true);
            }
            order.Add(new AurNeed(package, dependency));
        }

        foreach (var name in wanted) await Visit(name, false);
        return (order, repo);
    }

    public static async Task<Plan> PlanAsync(IReadOnlyList<string> install, IReadOnlyList<string> aur, IReadOnlyList<string> remove, bool upgrade = false)
    {
        Plan Failed(string why) => new([], [], [], [], [], [], [], why);
        if (!install.Concat(aur).Concat(remove).All(PacmanText.IsName)) return Failed("That is not a package name.");
        if (aur.Count > 0 && Aur.Off) return Failed($"The AUR is turned off in Settings, so these cannot be installed: {string.Join(", ", aur)}");
        try
        {
            if (!await Repo.RefreshAsync()) return Failed("Could not fetch the package databases.");
            var (needs, dependencies) = await ResolveAsync(aur,
                async n => (await Command.RunAsync("pacman", "-T", "--", n)).Code == 0,
                async n => (await Command.RunAsync("pacman", "-Sddp", "--dbpath", Repo.Database, "--", n)).Code == 0,
                Aur.InfoAsync);

            var added = new List<Change>();
            var removed = new List<Change>();
            if (remove.Count > 0)
            {
                var (code, output, errors) = await Command.RunAsync("pacman", ["-Rs", "--print", "--print-format", "%n %v", "--", .. remove]);
                if (code != 0) return Failed($"pacman cannot remove these:\n{output}{errors}");
                removed = PacmanText.Changes(output);
            }
            if (upgrade || install.Count > 0 || needs.Count > 0)
            {
                // -u: the whole system is updated in the same run.
                var (code, output, errors) = await Command.RunAsync("pacman",
                    ["-Su", "--print", "--print-format", "%n %v %s", "--dbpath", Repo.Database, "--", .. install, .. dependencies]);
                if (code != 0) return Failed($"pacman cannot install these:\n{output}{errors}");
                added = PacmanText.Changes(output);
            }

            var recipes = new List<Recipe>();
            foreach (var group in needs.GroupBy(n => n.Package.PackageBase))
            {
                if (!PacmanText.IsName(group.Key)) return Failed($"Unexpected AUR repository name: {group.Key}");
                var files = await Recipes.FetchAsync(group.Key);
                recipes.Add(new Recipe(group.Key, [.. group.Select(n => n.Package.Name)],
                    group.All(n => n.AsDependency), files) { Keys = Recipes.WantedKeys(group.Key) });
            }
            var news = added.Count > 0 ? (await Updates.NewsAsync() ?? []) : [];
            var going = removed.Select(c => c.Name).Concat(remove).ToHashSet();
            List<Extra> extras = [.. await Extras.ToInstallAsync(install, aur), .. await Extras.ToRemoveAsync(remove, going)];
            return new Plan([.. install], dependencies, [.. remove], added, removed, recipes, news, null) { Extras = extras };
        }
        catch (Exception e) when (e is InvalidOperationException or HttpRequestException or TaskCanceledException or IOException)
        {
            return Failed(e.Message);
        }
    }
}
