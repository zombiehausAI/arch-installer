namespace ArchUi.Packages;

/// What helps to decide whether to build an AUR package: what the AUR says about it, and what
/// its recipe would do.
public static class AurDetails
{
    /// The recipe's .SRCINFO as key and values. Per-architecture keys count under the plain one.
    public static ILookup<string, string> SrcInfo(string text) => text.Split('\n')
        .Select(line => line.Split(" = ", 2))
        .Where(pair => pair.Length == 2)
        .Select(pair => (Key: pair[0].Trim(), Value: pair[1].Trim()))
        .ToLookup(p => p.Key.Replace("_x86_64", ""), p => p.Value);

    private static readonly string[] Vcs = ["git", "svn", "hg", "bzr", "fossil"];

    // "name::git+https://host/path#tag=1" -> the address alone.
    private static string Address(string source) => source[(source.IndexOf("::", StringComparison.Ordinal) is var at and >= 0 ? at + 2 : 0)..];

    private static bool FromVcs(string source) => Vcs.Any(v =>
        Address(source).StartsWith($"{v}+", StringComparison.Ordinal) || Address(source).StartsWith($"{v}://", StringComparison.Ordinal));

    /// Downloads of the recipe (files that come with it are not downloads).
    public static List<string> Downloads(ILookup<string, string> info) =>
        [.. info["source"].Where(s => Address(s).Contains("://")).Select(Address).Distinct()];

    /// True when a download (not a version control checkout) has no checksum to be compared with.
    public static bool Unchecked(ILookup<string, string> info)
    {
        var sources = info["source"].ToList();
        var sums = info.Where(g => g.Key.EndsWith("sums", StringComparison.Ordinal)).Select(g => g.ToList()).ToList();
        return sources.Select((s, i) => (s, i)).Any(x => Address(x.s).Contains("://") && !FromVcs(x.s)
            && !sums.Any(list => x.i < list.Count && list[x.i] != "SKIP"));
    }

    private static string Date(long seconds) => DateTimeOffset.FromUnixTimeSeconds(seconds).ToString("yyyy-MM-dd");

    private static string Kind(AurPackage package, List<string> downloads) =>
        package.Name.EndsWith("-bin", StringComparison.Ordinal) ? "Installs a program already built by someone else"
        : downloads.Any(FromVcs) ? "Built here from the newest code of its repository (not a fixed release)"
        : "Built here from the files listed under \"Downloads from\"";

    public static List<string> Warnings(AurPackage package, ILookup<string, string>? info, DateTimeOffset now)
    {
        List<string> found = [];
        if (package.Maintainer is null) found.Add("Orphaned: nobody maintains this package.");
        if (package.OutOfDate is { } since) found.Add($"Flagged out of date since {Date(since)}.");
        if (package.LastModified > 0 && now - DateTimeOffset.FromUnixTimeSeconds(package.LastModified) > TimeSpan.FromDays(730))
            found.Add($"Not updated since {Date(package.LastModified)}.");
        if (package.NumVotes < 10) found.Add($"Few users have vouched for it ({package.NumVotes} votes).");
        if (info is null)
        {
            found.Add("The build recipe could not be downloaded, so it could not be examined.");
            return found;
        }
        if (info["install"].Any()) found.Add("It has an install script, which runs as root.");
        if (Unchecked(info)) found.Add("Some downloads have no checksum, so their contents are not verified.");
        return found;
    }

    public static List<Field> Fields(AurPackage package, ILookup<string, string>? info)
    {
        var downloads = info is null ? [] : Downloads(info);
        List<Field> fields =
        [
            new("Name", package.Name), new("Description", package.Description ?? ""), new("Version", package.Version),
            new("Website", package.Url ?? "none given"), new("AUR page", Page(package.Name)),
            new("Maintainer", package.Maintainer ?? "none (orphaned)"),
            new("Co-maintainers", string.Join(", ", package.CoMaintainers ?? [])),
            new("Submitted by", package.Submitter ?? ""),
            new("Votes", package.NumVotes.ToString()),
            new("Popularity", package.Popularity.ToString("0.00", System.Globalization.CultureInfo.InvariantCulture) + " (recent votes)"),
            new("First submitted", package.FirstSubmitted > 0 ? Date(package.FirstSubmitted) : ""),
            new("Last updated", package.LastModified > 0 ? Date(package.LastModified) : ""),
            new("Out of date", package.OutOfDate is { } since ? $"Flagged {Date(since)}" : "Not flagged"),
            new("License", string.Join(", ", package.License ?? [])),
        ];
        if (info is not null)
        {
            fields.Add(new("How it is made", Kind(package, downloads)));
            fields.Add(new("Downloads from", downloads.Count == 0 ? "nothing" : string.Join('\n', downloads)));
            fields.Add(new("Install script", info["install"].Any() ? $"{string.Join(", ", info["install"].Distinct())} (runs as root)" : "none"));
        }
        fields.AddRange(
        [
            new("Depends On", string.Join("  ", package.Depends ?? [])),
            new("Build needs", string.Join("  ", (package.MakeDepends ?? []).Concat(package.CheckDepends ?? []))),
            new("Optional Deps", string.Join('\n', package.OptDepends ?? [])),
            new("Conflicts With", string.Join("  ", package.Conflicts ?? [])),
            new("Provides", string.Join("  ", package.Provides ?? [])),
            new("Replaces", string.Join("  ", package.Replaces ?? [])),
        ]);
        return [.. fields.Where(f => f.Value.Length > 0)];
    }

    public static string Page(string name) => $"https://aur.archlinux.org/packages/{Uri.EscapeDataString(name)}";

    /// The website is typed in by the package's uploader: only web addresses are ever opened.
    public static List<string> Links(AurPackage package) =>
        [.. new[] { Page(package.Name), package.Url ?? "" }
            .Where(link => Uri.TryCreate(link, UriKind.Absolute, out var uri) && (uri.Scheme == Uri.UriSchemeHttp || uri.Scheme == Uri.UriSchemeHttps))];
}
