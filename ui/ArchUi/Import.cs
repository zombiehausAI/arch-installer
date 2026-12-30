using System.Text.Json;
using ArchUi.Packages;

namespace ArchUi;

/// Where a link leads: one text file, a gist, or a GitHub repository (or a folder of it).
public sealed record Link(string Kind, string Url, string Folder = "");

/// A file offered for picking out of a gist or a repository.
public sealed record ListFile(string Name, string Url);

/// Turns lists of package names from elsewhere into bundles. Only names are ever read out of
/// them: nothing in such a list is run.
public static class Import
{
    public const int LongestText = 200_000;
    public const int MostPackages = 2000;

    /// One package a line, "aur:NAME" or "NAME", with comments, list dashes and the version that
    /// "pacman -Q" adds passed over. Aur is null where the list does not say. Lines that are not
    /// that come back as they are.
    public static (List<(string Name, bool Aur)> Listed, List<string> Skipped) Read(string text)
    {
        var listed = new List<(string, bool)>();
        var skipped = new List<string>();
        foreach (var raw in text.Split('\n'))
        {
            var comment = raw.IndexOf('#');
            var words = (comment < 0 ? raw : raw[..comment])
                .Split([' ', '\t', '\r'], StringSplitOptions.RemoveEmptyEntries).ToList();
            if (words is ["-" or "*", _, ..]) words.RemoveAt(0);
            if (words.Count == 0) continue;
            if (words.Count == 2 && char.IsAsciiDigit(words[1][0])) words.RemoveAt(1);
            var aur = words[0].StartsWith("aur:", StringComparison.Ordinal);
            var name = aur ? words[0][4..] : words[0];
            if (words.Count == 1 && PacmanText.IsName(name)) listed.Add((name, aur));
            else skipped.Add(raw.Trim());
        }
        return ([.. listed.DistinctBy(p => p.Item1)], skipped);
    }

    /// Says where each name comes from. A repository package wins unless the list says AUR.
    public static (List<BundlePackage> Found, List<string> Unknown) Resolve(
        IEnumerable<(string Name, bool Aur)> listed, IReadOnlySet<string> repo, IReadOnlySet<string> aur)
    {
        var found = new List<BundlePackage>();
        var unknown = new List<string>();
        foreach (var (name, saysAur) in listed)
        {
            if (!saysAur && repo.Contains(name)) found.Add(new(name, false));
            else if (aur.Contains(name)) found.Add(new(name, true));
            else if (repo.Contains(name)) found.Add(new(name, false));
            else unknown.Add(name);
        }
        return (found, unknown);
    }

    /// Null for anything that is not a plain https address.
    public static Link? For(string? address)
    {
        if (!Uri.TryCreate(address?.Trim(), UriKind.Absolute, out var uri)
            || uri.Scheme != Uri.UriSchemeHttps || uri.UserInfo.Length > 0) return null;
        var parts = uri.AbsolutePath.Split('/', StringSplitOptions.RemoveEmptyEntries);
        switch (uri.Host)
        {
            case "gist.github.com" when parts is [var id] && IsGist(id):
                return new("gist", $"https://api.github.com/gists/{id}");
            case "gist.github.com" when parts is [_, var owned] && IsGist(owned):
                return new("gist", $"https://api.github.com/gists/{owned}");
            case "github.com" when parts is [var owner, var repo]:
                return Tree(owner, repo, "HEAD", "");
            case "github.com" when parts is [var owner, var repo, "tree", var branch, .. var folder]:
                return Tree(owner, repo, branch, string.Join('/', folder));
            case "github.com" when parts is [var owner, var repo, "blob", .. var file] && file.Length > 1:
                return new("file", $"https://raw.githubusercontent.com/{owner}/{repo}/{string.Join('/', file)}");
            case "gitlab.com" when uri.AbsolutePath.Contains("/-/blob/", StringComparison.Ordinal):
                return new("file", $"https://gitlab.com{uri.AbsolutePath.Replace("/-/blob/", "/-/raw/", StringComparison.Ordinal)}");
            default:
                return new("file", uri.AbsoluteUri);
        }
    }

    private static bool IsGist(string id) => id.Length >= 6 && id.All(char.IsAsciiHexDigit);

    private static Link Tree(string owner, string repo, string branch, string folder) =>
        new("repo", $"https://api.github.com/repos/{owner}/{Bare(repo)}/git/trees/{branch}?recursive=1|" +
            $"https://raw.githubusercontent.com/{owner}/{Bare(repo)}/{branch}/", folder);

    private static string Bare(string repo) => repo.EndsWith(".git", StringComparison.Ordinal) ? repo[..^4] : repo;

    /// Whether a file of a repository is likely to be a package list, by its name.
    public static bool LooksLikeList(string path)
    {
        var name = Path.GetFileName(path).ToLowerInvariant();
        var extension = Path.GetExtension(name);
        if (extension is ".bundle" or ".pkglist" or ".packages") return true;
        return extension is "" or ".txt" or ".lst" or ".list" or ".conf"
            && (name.Contains("pkg") || name.Contains("package") || name.Contains("aur") || name.Contains("pacman"))
            && name != "pkgbuild" && name != "pacman.conf";
    }

    /// The package lists in a repository's tree, as GitHub describes it.
    public static List<ListFile> RepoFiles(string json, Link link)
    {
        using var parsed = JsonDocument.Parse(json);
        var raw = link.Url.Split('|')[1];
        var folder = link.Folder.Length == 0 ? "" : $"{link.Folder}/";
        return [.. parsed.RootElement.GetProperty("tree").EnumerateArray()
            .Where(e => e.GetProperty("type").GetString() == "blob")
            .Select(e => e.GetProperty("path").GetString()!)
            .Where(p => p.StartsWith(folder, StringComparison.Ordinal) && LooksLikeList(p))
            .Take(200)
            .Select(p => new ListFile(p, raw + string.Join('/', p.Split('/').Select(Uri.EscapeDataString))))];
    }

    /// Every file of a gist, as GitHub describes it.
    public static List<ListFile> GistFiles(string json)
    {
        using var parsed = JsonDocument.Parse(json);
        return [.. parsed.RootElement.GetProperty("files").EnumerateObject()
            .Select(f => new ListFile(f.Name, f.Value.GetProperty("raw_url").GetString()!))
            .Where(f => f.Url.StartsWith("https://", StringComparison.Ordinal))];
    }

    private static readonly HttpClient Http = new()
    {
        Timeout = TimeSpan.FromSeconds(20),
        MaxResponseContentBufferSize = 4_000_000,
        DefaultRequestHeaders = { { "User-Agent", "arch-control" } },
    };

    /// The text at an address, or what to tell the user instead.
    public static async Task<(string? Text, string? Error)> FetchAsync(string url)
    {
        try
        {
            using var answer = await Http.GetAsync(url);
            if (!answer.IsSuccessStatusCode)
            {
                return (null, (int)answer.StatusCode is 403 or 429
                    ? "GitHub is limiting requests. Wait a while, or paste the list instead."
                    : $"Nothing could be read there ({(int)answer.StatusCode}). Is it public?");
            }
            if (answer.Content.Headers.ContentType?.MediaType == "text/html")
                return (null, "That is a web page, not a list. Link to the raw file.");
            return (await answer.Content.ReadAsStringAsync(), null);
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException)
        {
            return (null, "That address could not be read.");
        }
    }
}
