using System.Globalization;
using System.Text.RegularExpressions;

namespace ArchUi;

/// A font family and its size in points, as desktops give it.
public sealed record Font(string Family, double Size);

/// The window's font: the desktop's, unless the user chose one. The choice is theirs alone and
/// needs no password; it is two lines in ~/.config/arch-control/font.
public static partial class Fonts
{
    public const double Smallest = 7, Largest = 20;

    private static string Config => Environment.GetEnvironmentVariable("XDG_CONFIG_HOME") is { Length: > 0 } set
        ? set : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".config");

    private static string Chosen => Path.Combine(Config, "arch-control", "font");

    // "Noto Sans Semi-Bold 10": the styles between the family and the size are not part of it.
    [GeneratedRegex(@"^(?<family>.+?),?(?:\s+(?:Regular|Book|Medium|Semi-?Bold|Bold|Light|Italic|Oblique))*\s+(?<size>\d+(\.\d+)?)$",
        RegexOptions.IgnoreCase)]
    private static partial Regex GtkPattern();

    /// From a GTK or gsettings font name, quoted or not; null when it is not one.
    public static Font? ParseGtk(string? text)
    {
        var match = GtkPattern().Match(text?.Trim().Trim('\'') ?? "");
        return match.Success ? Make(match.Groups["family"].Value.TrimEnd(',', ' '), match.Groups["size"].Value) : null;
    }

    /// From KDE's "font=Noto Sans,10,-1,5,...".
    public static Font? ParseKde(IEnumerable<string> lines)
    {
        var general = false;
        foreach (var line in lines)
        {
            if (line.StartsWith('[')) general = line == "[General]";
            else if (general && line.StartsWith("font=", StringComparison.Ordinal))
                return line[5..].Split(',') is [var family, var size, ..] ? Make(family, size) : null;
        }
        return null;
    }

    private static Font? Make(string family, string size) =>
        family.Length > 0 && double.TryParse(size, NumberStyles.Float, CultureInfo.InvariantCulture, out var points)
        && points is >= Smallest and <= Largest ? new Font(family, points) : null;

    public static async Task<Font?> DesktopAsync()
    {
        if (Environment.GetEnvironmentVariable("XDG_CURRENT_DESKTOP")?.Contains("KDE", StringComparison.Ordinal) == true)
        {
            var globals = Path.Combine(Config, "kdeglobals");
            if (File.Exists(globals) && ParseKde(File.ReadLines(globals)) is { } kde) return kde;
        }
        else
        {
            var (code, output, _) = await Command.RunAsync("gsettings", "get", "org.gnome.desktop.interface", "font-name");
            if (code == 0 && ParseGtk(output) is { } gnome) return gnome;
        }
        var ini = Path.Combine(Config, "gtk-3.0", "settings.ini");
        var name = File.Exists(ini)
            ? File.ReadLines(ini).FirstOrDefault(l => l.StartsWith("gtk-font-name=", StringComparison.Ordinal))?[14..]
            : null;
        return ParseGtk(name);
    }

    /// Every installed family, by its first name.
    public static async Task<List<string>> FamiliesAsync()
    {
        var (_, output, _) = await Command.RunAsync("fc-list", "--format", "%{family[0]}\n");
        return [.. Command.Lines(output).Distinct().Order(StringComparer.OrdinalIgnoreCase)];
    }

    /// What the user chose; null to follow the desktop.
    public static Font? Load() =>
        File.Exists(Chosen) && File.ReadAllLines(Chosen) is [var family, var size] ? Make(family, size) : null;

    /// Keeps the choice; with no family, goes back to the desktop's font.
    public static void Save(string family, string size)
    {
        if (family.Length == 0)
        {
            File.Delete(Chosen);
            return;
        }
        if (Make(family, size) is null) return;
        Directory.CreateDirectory(Path.GetDirectoryName(Chosen)!);
        File.WriteAllLines(Chosen, [family, size]);
    }
}
