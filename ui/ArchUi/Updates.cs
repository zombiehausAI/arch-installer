using System.Globalization;
using System.Xml.Linq;

namespace ArchUi;

public sealed record Package(string Name, string From, string To, string Source);

public sealed record News(string Title, string Date, string Link);

/// The helper commands: what is installed, the newest release of their channel, and whether
/// this window can update them.
public sealed record ToolsState(string Installed, string Latest, string Channel, bool Newer);

public sealed record UpdateReport(List<Package> Packages, List<News> News, bool NewTools, List<string> Errors, ToolsState? Tools = null);

/// What is waiting, and the Arch news to read first. Looking only; no root.
public static class Updates
{
    private const string Feed = "https://archlinux.org/feeds/news/";
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(15) };

    public static async Task<UpdateReport> CheckAsync()
    {
        // checkupdates exits 2, and paru 1, when there is nothing to update.
        var repo = PackagesAsync("Arch", 2, "checkupdates");
        var aur = Packages.Aur.Off
            ? Task.FromResult<List<Package>?>([])
            : PackagesAsync("AUR", 1, "paru", "-Qua");
        var tools = Command.RunAsync("arch-tools", "check");
        var news = NewsAsync();
        var channel = Helpers.Has("arch-channel", "development") ? Command.RunAsync("arch-channel") : null;
        var errors = new List<string>();
        var (repoList, aurList, toolsResult) = (await repo, await aur, await tools);
        if (repoList is null) errors.Add("Could not check the Arch packages.");
        if (aurList is null) errors.Add("Could not check the AUR packages.");
        if (toolsResult.Code != 0) errors.Add("Could not check for newer helper commands.");
        var latest = await news;
        if (latest is null) errors.Add("Could not fetch the Arch news.");
        var state = ParseTools(toolsResult.Output, channel is null ? "" : (await channel).Output.Trim());
        return new UpdateReport([.. repoList ?? [], .. aurList ?? []], latest ?? [], state.Newer, errors, state);
    }

    /// From what "arch-tools check" prints.
    public static ToolsState ParseTools(string output, string channel)
    {
        string Value(string label) => Command.Lines(output)
            .FirstOrDefault(l => l.StartsWith(label, StringComparison.Ordinal))?[label.Length..].Trim() ?? "";
        return new ToolsState(Value("Installed tools:"), Value("Latest release:"), channel, output.Contains("Update available"));
    }

    public static readonly string[] Frequencies = ["daily", "weekly", "monthly", "never"];

    /// Sets how often the background check runs, when asked to, and returns how often it does.
    /// Null if the installed helper cannot say: an older one would run a whole check instead.
    public static async Task<string?> EveryAsync(string? wanted)
    {
        if (!Helpers.Has("arch-check-updates", "--every")) return null;
        if (wanted is not null && Frequencies.Contains(wanted))
        {
            var (failed, _, errors) = await Command.RunAsync("arch-check-updates", "--every", wanted);
            if (failed != 0) throw new InvalidOperationException($"Could not change it. {errors.Trim()}");
        }
        var (code, output, _) = await Command.RunAsync("arch-check-updates", "--every");
        return code == 0 && Frequencies.Contains(output.Trim()) ? output.Trim() : null;
    }

    private static async Task<List<Package>?> PackagesAsync(string source, int none, string file, params string[] arguments)
    {
        var (code, output, _) = await Command.RunAsync(file, arguments);
        return code == 0 || code == none ? Parse(output, source) : null;
    }

    /// Lines such as "name 1.0-1 -> 1.1-1".
    public static List<Package> Parse(string output, string source) =>
        [.. Command.Lines(output)
            .Select(l => l.Split(' ', StringSplitOptions.RemoveEmptyEntries))
            .Where(w => w.Length >= 4 && w[2] == "->")
            .Select(w => new Package(w[0], w[1], w[3], source))];

    public static async Task<List<News>?> NewsAsync()
    {
        try
        {
            return ParseNews(await Http.GetStringAsync(Feed));
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or System.Xml.XmlException)
        {
            return null;
        }
    }

    /// The five newest entries of the RSS feed. Only links to archlinux.org are kept.
    public static List<News> ParseNews(string feed) =>
        [.. XDocument.Parse(feed).Descendants("item").Take(5).Select(item =>
        {
            var link = (string?)item.Element("link") ?? "";
            var date = DateTimeOffset.TryParse((string?)item.Element("pubDate"), CultureInfo.InvariantCulture, out var when)
                ? when.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)
                : "";
            return new News((string?)item.Element("title") ?? "", date,
                link.StartsWith("https://archlinux.org/", StringComparison.Ordinal) ? link : "");
        })];
}
