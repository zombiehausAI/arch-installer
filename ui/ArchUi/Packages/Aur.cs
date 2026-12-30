using System.IO.Compression;
using System.Text.Json;

namespace ArchUi.Packages;

public sealed record AurPackage(
    string Name, string PackageBase, string Version, string? Description, string? Url, string? Maintainer,
    int NumVotes, long? OutOfDate, string[]? Depends, string[]? MakeDepends, string[]? CheckDepends,
    string[]? OptDepends)
{
    public string[]? CoMaintainers { get; init; }
    public string? Submitter { get; init; }
    public double Popularity { get; init; }
    public long FirstSubmitted { get; init; }
    public long LastModified { get; init; }
    public string[]? License { get; init; }
    public string[]? Conflicts { get; init; }
    public string[]? Provides { get; init; }
    public string[]? Replaces { get; init; }
    public string[]? Keywords { get; init; }
}

/// The AUR's RPC interface.
public static class Aur
{
    private const string Rpc = "https://aur.archlinux.org/rpc/v5";
    // The AUR answers a request without a User-Agent with a bot check instead of JSON.
    private static readonly HttpClient Http = new()
    {
        Timeout = TimeSpan.FromSeconds(20),
        DefaultRequestHeaders = { { "User-Agent", "arch-control" } },
    };

    /// "arch-settings aur off": nothing is listed, looked up, checked or built.
    public static bool Off => File.Exists("/etc/arch-installer/no-aur");

    private sealed record Answer(List<AurPackage>? Results);

    public static List<AurPackage> Read(string json) =>
        JsonSerializer.Deserialize<Answer>(json, JsonSerializerOptions.Web)?.Results ?? [];

    /// Every package of the AUR, from the list it publishes. About 16 MB, fetched once a day.
    public static async Task<List<AurPackage>> AllAsync(bool refresh)
    {
        if (Off) return [];
        var file = Path.Combine(Repo.Cache, "aur-list-ext.json.gz");
        if (refresh || !File.Exists(file) || DateTime.UtcNow - File.GetLastWriteTimeUtc(file) > TimeSpan.FromDays(1))
        {
            Directory.CreateDirectory(Repo.Cache);
            var fresh = await Http.GetByteArrayAsync("https://aur.archlinux.org/packages-meta-ext-v1.json.gz");
            // Written beside it first, so that a broken download does not replace a good list.
            await File.WriteAllBytesAsync($"{file}.new", fresh);
            File.Move($"{file}.new", file, overwrite: true);
        }
        await using var stream = new GZipStream(File.OpenRead(file), CompressionMode.Decompress);
        return await JsonSerializer.DeserializeAsync<List<AurPackage>>(stream, JsonSerializerOptions.Web) ?? [];
    }

    public static async Task<List<AurPackage>> InfoAsync(IEnumerable<string> names)
    {
        var query = string.Join('&', names.Select(n => $"arg[]={Uri.EscapeDataString(n)}"));
        return Off || query.Length == 0 ? [] : Read(await Http.GetStringAsync($"{Rpc}/info?{query}"));
    }
}
