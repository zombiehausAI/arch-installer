namespace ArchUi.Packages;

/// An optional dependency the review offers to install, or to remove, along with a package.
/// Note says who else likes to have it.
public sealed record Extra(string Name, string Of, string Why, bool Installed, string Note = "");

public static class Extras
{
    /// pacman's "Optional Deps" (or the AUR's list): "name>=1: why [installed]".
    public static List<(string Name, string Why)> Parse(IEnumerable<string> lines) =>
        [.. lines.Select(l => l.Replace("[installed]", "").Trim())
            .Select(l => (Name: PacmanText.Bare(l), Why: l.IndexOf(": ", StringComparison.Ordinal) is var at and >= 0 ? l[(at + 2)..] : ""))
            .Where(o => o.Name != "None" && PacmanText.IsName(o.Name))];

    private static List<string> Words(string? value) =>
        [.. (value ?? "").Split([' ', '\n'], StringSplitOptions.RemoveEmptyEntries).Where(w => w != "None")];

    /// Whether an installed optional dependency may go: nothing that stays requires it.
    /// The note names the packages that stay and list it as optional.
    public static (bool Free, string Note) CanGo(IReadOnlyDictionary<string, string> info, ISet<string> going)
    {
        if (Words(info.GetValueOrDefault("Required By")).Any(w => !going.Contains(w))) return (false, "");
        var others = Words(info.GetValueOrDefault("Optional For")).Where(w => !going.Contains(w)).ToList();
        return (true, others.Count > 0 ? $"also optional for {string.Join(", ", others)}" : "");
    }

    /// For packages to be installed: the optional dependencies not there yet (or marked too).
    public static async Task<List<Extra>> ToInstallAsync(IReadOnlyList<string> repo, IReadOnlyList<string> aur)
    {
        var sources = new List<(string Of, IEnumerable<string> Lines)>();
        if (repo.Count > 0)
        {
            var (_, output, _) = await Command.RunAsync("pacman", ["-Si", "--dbpath", Repo.Database, "--", .. repo]);
            sources.AddRange(PacmanText.Blocks(output).Where(b => b.ContainsKey("Name") && b.ContainsKey("Optional Deps"))
                .Select(b => (b["Name"], (IEnumerable<string>)b["Optional Deps"].Split('\n'))));
        }
        if (aur.Count > 0) sources.AddRange((await Aur.InfoAsync(aur)).Select(p => (p.Name, (IEnumerable<string>)(p.OptDepends ?? []))));
        var marked = repo.Concat(aur).ToHashSet();
        var found = new List<Extra>();
        foreach (var (of, lines) in sources)
        {
            foreach (var (name, why) in Parse(lines))
            {
                if (found.Any(e => e.Name == name)) continue;
                if (marked.Contains(name) || (await Command.RunAsync("pacman", "-T", "--", name)).Code != 0)
                    found.Add(new Extra(name, of, why, false));
            }
        }
        return found;
    }

    /// For packages to be removed: their installed optional dependencies that nothing requires.
    public static async Task<List<Extra>> ToRemoveAsync(IReadOnlyList<string> remove, ISet<string> going)
    {
        if (remove.Count == 0) return [];
        var (_, output, _) = await Command.RunAsync("pacman", ["-Qi", "--", .. remove]);
        var found = new List<Extra>();
        foreach (var block in PacmanText.Blocks(output).Where(b => b.ContainsKey("Name") && b.ContainsKey("Optional Deps")))
        {
            foreach (var (name, why) in Parse(block["Optional Deps"].Split('\n')))
            {
                if (found.Any(e => e.Name == name)) continue;
                var (code, about, _) = await Command.RunAsync("pacman", "-Qi", "--", name);
                if (code != 0 || PacmanText.Blocks(about).FirstOrDefault() is not { } info) continue;
                // A name that only "provides" the dependency is left alone.
                if (info.GetValueOrDefault("Name") != name) continue;
                var (free, note) = CanGo(info, going);
                if (free) found.Add(new Extra(name, block["Name"], why, true, note));
            }
        }
        return found;
    }
}
