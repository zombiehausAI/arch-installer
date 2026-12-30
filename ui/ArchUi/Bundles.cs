using System.Text.RegularExpressions;

namespace ArchUi;

public sealed record BundlePackage(string Name, bool Aur);

/// One of the user's own bundles. Installed lists the packages this bundle brought in; only
/// those are ever offered for removal, and Removable is what of them may go right now.
public sealed record Bundle(string Name, List<BundlePackage> Packages, List<string> Installed)
{
    public List<string> Removable { get; init; } = [];
    /// The address it was imported from, where it can be looked at again.
    public string? Source { get; init; }
}

/// The user's own bundles: a plain list of package names each, so that a file can be copied to
/// another PC. What a bundle installed here is kept apart, in the state folder.
public sealed partial class Bundles(string folder, string state)
{
    private const string Header = "# Arch Control bundle. One package a line; aur:NAME for one from the AUR.";

    private const string From = "# source: ";

    public string Folder => folder;

    /// The bundle's file as it is, for sharing.
    public string Text(string name) => File.ReadAllText(FileOf(name));

    public static Bundles ForUser()
    {
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        string Base(string variable, params string[] fallback) =>
            Environment.GetEnvironmentVariable(variable) is { Length: > 0 } set ? set : Path.Combine([home, .. fallback]);
        return new Bundles(Path.Combine(Base("XDG_CONFIG_HOME", ".config"), "arch-control", "bundles"),
            Path.Combine(Base("XDG_STATE_HOME", ".local", "state"), "arch-control", "bundles"));
    }

    // The name is the file's name, so nothing that could leave the folder.
    [GeneratedRegex(@"^[A-Za-z0-9][A-Za-z0-9 ._+-]{0,39}\z")]
    private static partial Regex NamePattern();

    public static bool IsName(string? name) => name is not null && NamePattern().IsMatch(name);

    public static List<BundlePackage> Parse(IEnumerable<string> lines) =>
        [.. lines.Select(l => l.Trim())
            .Where(l => l.Length > 0 && !l.StartsWith('#'))
            .Select(l => l.StartsWith("aur:", StringComparison.Ordinal) ? new BundlePackage(l[4..], true) : new BundlePackage(l, false))
            .Where(p => Packages.PacmanText.IsName(p.Name))
            .DistinctBy(p => p.Name)];

    public List<Bundle> List() => !Directory.Exists(folder) ? [] :
        [.. Directory.GetFiles(folder, "*.bundle")
            .Select(Path.GetFileNameWithoutExtension)
            .Where(IsName)
            .Order(StringComparer.OrdinalIgnoreCase)
            .Select(n => Find(n)!)];

    public Bundle? Find(string? name)
    {
        if (!IsName(name) || !File.Exists(FileOf(name!))) return null;
        var installed = File.Exists(StateOf(name!)) ? Parse(File.ReadAllLines(StateOf(name!))).Select(p => p.Name).ToList() : [];
        var lines = File.ReadAllLines(FileOf(name!));
        var source = lines.FirstOrDefault(l => l.StartsWith(From, StringComparison.Ordinal))?[From.Length..].Trim();
        return new Bundle(name!, Parse(lines), installed) { Source = source };
    }

    /// Makes the bundle, or adds to it when there is one of that name.
    public bool Save(string? name, IEnumerable<BundlePackage> packages, string? source = null) =>
        IsName(name) && Write(name!, (Find(name)?.Packages ?? []).Concat(packages), source ?? Find(name)?.Source);

    /// Puts these packages in place of what the bundle had.
    public bool Replace(string? name, IEnumerable<BundlePackage> packages) =>
        Find(name) is { } bundle && Write(bundle.Name, packages, bundle.Source);

    private bool Write(string name, IEnumerable<BundlePackage> packages, string? source)
    {
        var all = packages.Where(p => Packages.PacmanText.IsName(p.Name)).DistinctBy(p => p.Name).ToList();
        if (all.Count == 0) return false;
        Directory.CreateDirectory(folder);
        // One line only, whatever the address holds.
        string[] from = source is { Length: > 0 } && !source.Any(char.IsControl) ? [From + source] : [];
        File.WriteAllLines(FileOf(name), [Header, .. from, .. all.Select(p => p.Aur ? $"aur:{p.Name}" : p.Name)]);
        return true;
    }

    public void Record(string name, IEnumerable<string> installed)
    {
        if (Find(name) is not { } bundle) return;
        var all = bundle.Installed.Union(installed).ToList();
        if (all.Count == 0) return;
        Directory.CreateDirectory(state);
        File.WriteAllLines(StateOf(name), all);
    }

    public void Delete(string? name)
    {
        if (!IsName(name)) return;
        File.Delete(FileOf(name!));
        if (Directory.Exists(state)) File.Delete(StateOf(name!));
    }

    /// What of the candidates may be removed: nothing another bundle or app uses, and nothing a
    /// package that stays requires.
    public static List<string> Removable(IEnumerable<string> candidates, ISet<string> used,
        IReadOnlyDictionary<string, List<string>> requiredBy)
    {
        var going = candidates.Where(c => !used.Contains(c)).ToHashSet();
        // Keeping one can mean keeping what it needs, so again until nothing changes.
        while (going.RemoveWhere(name => requiredBy.GetValueOrDefault(name)?.Any(by => !going.Contains(by)) == true) > 0) { }
        return [.. going.Order(StringComparer.Ordinal)];
    }

    private string FileOf(string name) => Path.Combine(folder, $"{name}.bundle");

    private string StateOf(string name) => Path.Combine(state, name);
}
