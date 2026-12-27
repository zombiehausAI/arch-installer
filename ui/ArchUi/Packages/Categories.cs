using System.IO.Compression;
using System.Xml;
using System.Xml.Linq;

namespace ArchUi.Packages;

/// The category of each desktop application, from Arch's AppStream data (the
/// archlinux-appstream-data package). It covers installed and not installed apps alike.
public static class Categories
{
    private const string Folder = "/usr/share/swcatalog/xml";

    // The main categories of the freedesktop menu specification; others are refinements.
    private static readonly string[] Main =
        ["Game", "Development", "Office", "Graphics", "Network", "AudioVideo", "Education", "Science", "Settings", "System", "Utility"];

    private static Dictionary<string, string>? cached;

    // The AUR has no categories, only keywords its uploaders type in. Order decides a tie.
    private static readonly (string Category, string Words)[] Keywords =
    [
        ("Game", "game games gaming minecraft puzzle roguelike emulator"),
        ("Network", "browser web-browser chat vpn torrent email discord messenger irc matrix telegram ssh network proxy downloader dns"),
        ("AudioVideo", "audio music video player music-player video-player media streaming radio ffmpeg obs youtube"),
        ("Graphics", "image graphics photo 3d cad drawing screenshot wallpaper"),
        ("Office", "office pdf notes markdown todo productivity spreadsheet ebook"),
        ("Development", "development programming ide compiler sdk library git debugger"),
        ("Education", "education learning"),
        ("Science", "science astronomy math mathematics chemistry physics bioinformatics"),
        ("Settings", "settings configuration"),
        ("System", "system monitor monitoring systemd kernel driver backup pacman grub"),
        ("Utility", "utility utilities tool file-manager launcher clipboard calculator archive"),
    ];

    // Endings that name another build of the same program.
    private static readonly string[] Variants = ["-git", "-bin", "-appimage", "-nightly", "-beta", "-dev", "-hg", "-svn", "-latest", "-stable"];

    /// The category of an AUR package: that of the official application it is a build of, else
    /// what most of its keywords say. Empty when neither tells.
    public static string ForAur(string name, IEnumerable<string>? keywords, IReadOnlyDictionary<string, string> official)
    {
        var plain = name;
        while (true)
        {
            if (official.TryGetValue(plain, out var known)) return known;
            if (Variants.FirstOrDefault(v => plain.EndsWith(v, StringComparison.Ordinal)) is not { } ending) break;
            plain = plain[..^ending.Length];
        }
        var words = (keywords ?? []).Select(k => k.ToLowerInvariant()).ToHashSet();
        var best = Keywords.MaxBy(k => k.Words.Split(' ').Count(words.Contains));
        return best.Words.Split(' ').Any(words.Contains) ? best.Category : "";
    }

    public static Dictionary<string, string> Load()
    {
        if (cached is { Count: > 0 }) return cached;
        var found = new Dictionary<string, string>();
        if (Directory.Exists(Folder))
        {
            foreach (var file in Directory.EnumerateFiles(Folder, "*.xml.gz"))
            {
                try
                {
                    using var stream = new GZipStream(File.OpenRead(file), CompressionMode.Decompress);
                    Read(XDocument.Load(stream), found);
                }
                catch (Exception e) when (e is IOException or XmlException or InvalidDataException)
                {
                    Console.Error.WriteLine($"arch-ui: {file}: {e.Message}");
                }
            }
        }
        return cached = found;
    }

    public static void Read(XDocument catalog, Dictionary<string, string> into)
    {
        foreach (var component in catalog.Root?.Elements("component") ?? [])
        {
            var package = (string?)component.Element("pkgname");
            var listed = component.Element("categories")?.Elements("category").Select(c => c.Value).ToHashSet();
            if (package is null || listed is null || into.ContainsKey(package)) continue;
            if (Main.FirstOrDefault(listed.Contains) is { } category) into[package] = category;
        }
    }
}
