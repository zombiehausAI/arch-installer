using System.Text.RegularExpressions;

namespace ArchUi.Packages;

/// Reads what pacman prints.
public static partial class PacmanText
{
    [GeneratedRegex(@"^[a-zA-Z0-9@_+][a-zA-Z0-9@._+-]*$")]
    private static partial Regex NamePattern();

    public static bool IsName(string? name) => name is { Length: > 0 and < 200 } && NamePattern().IsMatch(name);

    /// "pacman -Si" or "-Qi": "Name : value", long values going on in indented lines.
    public static List<Field> Info(string output)
    {
        var fields = new List<Field>();
        foreach (var line in output.Split('\n'))
        {
            // Only the first package of the output counts.
            if (line.Length == 0)
            {
                if (fields.Count > 0) break;
                continue;
            }
            var colon = line.IndexOf(" : ", StringComparison.Ordinal);
            if (!char.IsWhiteSpace(line[0]) && colon > 0)
                fields.Add(new Field(line[..colon].Trim(), line[(colon + 3)..].Trim()));
            else if (fields.Count > 0)
                fields[^1] = fields[^1] with { Value = $"{fields[^1].Value}\n{line.Trim()}" };
        }
        return fields;
    }

    /// Every package of a long "-Si" or "-Qi" listing, one dictionary each.
    public static IEnumerable<Dictionary<string, string>> Blocks(string output) =>
        output.Split("\n\n", StringSplitOptions.RemoveEmptyEntries)
            .Select(block => Info(block.TrimStart('\n')).ToDictionary(f => f.Name, f => f.Value));

    /// "1.50 MiB" to bytes; 0 when it is not a size.
    public static long Bytes(string? size)
    {
        var words = size?.Split(' ') ?? [];
        if (words.Length != 2 || !double.TryParse(words[0], System.Globalization.CultureInfo.InvariantCulture, out var number)) return 0;
        var power = Array.IndexOf(["B", "KiB", "MiB", "GiB"], words[1]);
        return power < 0 ? 0 : (long)(number * Math.Pow(1024, power));
    }

    /// Lines of "name version size", from --print-format '%n %v %s'.
    public static List<Change> Changes(string output) =>
        [.. Command.Lines(output)
            .Select(l => l.Split(' '))
            .Where(w => w.Length >= 2 && IsName(w[0]))
            .Select(w => new Change(w[0], w[1], w.Length > 2 && long.TryParse(w[2], out var size) ? size : 0))];

    /// "name>=2.0" or "name: why" to "name".
    public static string Bare(string dependency) => dependency.Split(['<', '>', '=', ':'])[0].Trim();

    /// The package name in "name-version-release-arch.pkg.tar.zst".
    public static string FromFile(string path)
    {
        var file = Path.GetFileName(path);
        var parts = file.Split('-');
        return parts.Length > 3 ? string.Join('-', parts[..^3]) : file;
    }
}
