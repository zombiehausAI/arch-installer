using System.Text.Json;
using ArchUi.Packages;

namespace ArchUi;

/// Bundles from a pasted list, a file, a link or this PC; sharing them; and looking whether the
/// list a bundle came from has changed. Nothing is saved before it was shown.
public sealed partial class Bridge
{
    // As last shown: only these files can be picked, and only these packages saved.
    private List<ListFile> offered = [];
    private (List<BundlePackage> Packages, string? Source) previewed = ([], null);
    private (string Name, List<BundlePackage> Latest)? changes;

    /// Asks where to save a file, with the system's file dialog.
    public Func<string, string?>? PickSave { get; set; }

    private async Task<bool> HandleImportAsync(Request request)
    {
        switch (request.Command)
        {
            case "importtext" when request.Term is { } text:
                await PreviewListAsync(text, null);
                break;
            case "importlink":
                await OpenLinkAsync(request.Link);
                break;
            case "importfile" when offered.Find(f => f.Name == request.Name) is { } picked:
                await PreviewAddressAsync(picked.Url);
                break;
            case "importinstalled":
                var mine = (await Repo.NamesAsync("-Qqen")).Order(StringComparer.Ordinal)
                    .Concat((await Repo.NamesAsync("-Qqem")).Order(StringComparer.Ordinal).Select(n => $"aur:{n}"));
                await PreviewListAsync(string.Join('\n', mine), null);
                break;
            case "importsave":
                SaveImport(request);
                break;
            // The file may have been edited by hand, so the address is judged again.
            case "bundlecheck" when bundles.Find(request.Name) is { Source: { } source } bundle && Import.For(source) is not null:
                await CheckChangesAsync(bundle, source);
                break;
            case "bundleupdate" when changes is var (name, latest) && name == request.Name && bundles.Find(name) is { } old:
                var kept = request.Choice == "match" ? latest : [.. old.Packages, .. latest];
                var updated = bundles.Replace(name, kept);
                changes = null;
                Reply("bundlesaved", new { Name = name, Error = updated ? null : "The bundle could not be saved." });
                break;
            case "bundleshare" when bundles.Find(request.Name) is { } shared:
                Reply("bundleshare", new { shared.Name, Text = bundles.Text(shared.Name) });
                break;
            case "bundleexport" when bundles.Find(request.Name) is { } exported:
                // Before anything is awaited: the dialog belongs to the window's thread.
                if (PickSave?.Invoke($"{exported.Name}.bundle") is { Length: > 0 } path)
                {
                    await File.WriteAllTextAsync(path, bundles.Text(exported.Name));
                }
                break;
            default:
                return false;
        }
        return true;
    }

    private async Task OpenLinkAsync(string? address)
    {
        offered = [];
        if (Import.For(address) is not { } link)
        {
            Reply("importpreview", new { Error = "Give an address that starts with https://" });
            return;
        }
        if (link.Kind == "file")
        {
            await PreviewAddressAsync(link.Url);
            return;
        }
        var (json, problem) = await Import.FetchAsync(link.Url.Split('|')[0]);
        if (json is not null)
        {
            try
            {
                offered = link.Kind == "gist" ? Import.GistFiles(json) : Import.RepoFiles(json, link);
                problem = offered.Count == 0 ? "No file there looks like a package list. Link to the file itself." : null;
            }
            catch (Exception e) when (e is JsonException or KeyNotFoundException or InvalidOperationException)
            {
                problem = "GitHub's answer could not be read.";
            }
        }
        // A gist of one file needs no picking.
        if (offered.Count == 1 && link.Kind == "gist") await PreviewAddressAsync(offered[0].Url);
        else Reply("importfiles", new { Files = offered.Select(f => f.Name), Error = problem });
    }

    private async Task PreviewAddressAsync(string url)
    {
        var (text, problem) = await Import.FetchAsync(url);
        if (text is null) Reply("importpreview", new { Error = problem });
        else await PreviewListAsync(text, url);
    }

    private async Task<(List<BundlePackage> Found, List<string> Unknown, string? Error)> ResolveAsync(string text)
    {
        if (text.Length > Import.LongestText) return ([], [], "That is too large to be a package list.");
        var (listed, skipped) = Import.Read(text);
        if (listed.Count == 0) return ([], [], "There are no package names in it: one a line.");
        if (listed.Count > Import.MostPackages) return ([], [], $"That is more than {Import.MostPackages} packages.");
        var repo = await Repo.NamesAsync("-Slq");
        // The AUR's list is only fetched when something is not in the repositories.
        var aur = new HashSet<string>();
        if (listed.Any(p => p.Aur || !repo.Contains(p.Name)))
        {
            try
            {
                aur = [.. (await Aur.AllAsync(false)).Select(p => p.Name)];
            }
            catch (Exception e) when (e is HttpRequestException or TaskCanceledException or JsonException or IOException or InvalidDataException)
            {
                return ([], [], "The AUR list could not be loaded, so the names cannot be checked.");
            }
        }
        var (found, unknown) = Import.Resolve(listed, repo, aur);
        return (found, [.. unknown, .. skipped], found.Count == 0 ? "None of those names is a package." : null);
    }

    private async Task PreviewListAsync(string text, string? source)
    {
        var (found, unknown, problem) = await ResolveAsync(text);
        previewed = (found, source);
        var have = await Curated.InstalledAsync();
        Reply("importpreview", new
        {
            Packages = found.Select(p => new { p.Name, p.Aur, Installed = have.Contains(p.Name) }),
            Unknown = unknown.Take(50),
            Source = source,
            Error = problem,
        });
    }

    // Only what was shown is saved, and never over a bundle that is already there.
    private void SaveImport(Request request)
    {
        var wanted = (request.Install ?? []).Concat(request.InstallAur ?? []).ToHashSet();
        var taken = bundles.Find(request.Name) is not null;
        var saved = !taken && bundles.Save(request.Name, previewed.Packages.Where(p => wanted.Contains(p.Name)), previewed.Source);
        Reply("bundlesaved", new { request.Name, Error = saved ? null : taken
            ? $"There is already a bundle named {request.Name}. Pick another name."
            : "Tick at least one package. A name is letters, numbers, spaces and . _ + -, up to 40." });
    }

    private async Task CheckChangesAsync(Bundle bundle, string source)
    {
        changes = null;
        var (text, problem) = await Import.FetchAsync(source);
        List<BundlePackage> found = [];
        if (text is not null) (found, _, problem) = await ResolveAsync(text);
        if (problem is null) changes = (bundle.Name, found);
        var have = bundle.Packages.Select(p => p.Name).ToHashSet();
        var there = found.Select(p => p.Name).ToHashSet();
        Reply("bundlechanges", new
        {
            bundle.Name,
            Added = problem is null ? found.Where(p => !have.Contains(p.Name)) : [],
            Removed = problem is null ? have.Where(n => !there.Contains(n)) : [],
            Error = problem,
        });
    }
}
