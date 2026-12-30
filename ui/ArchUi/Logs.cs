using System.Text;
using System.Text.RegularExpressions;

namespace ArchUi;

/// The logs the Logs page offers: the tools' own files, and parts of the journal. Read only.
public static partial class Logs
{
    public const int Kept = 1000;
    private const int Bytes = 256 * 1024;

    private static readonly Dictionary<string, string> Files = new()
    {
        ["packages"] = "/var/log/arch-pkg.log",
        ["portable"] = "/var/log/arch-portable.log",
    };

    private static readonly Dictionary<string, string[]> Journal = new()
    {
        ["system"] = ["-b", "-p", "err"],
        ["app"] = ["-b", "-t", "arch-ui"],
        ["disks"] = ["-u", "arch-disks-task.service"],
    };

    public static bool Known(string name) => Files.ContainsKey(name) || Journal.ContainsKey(name);

    /// The last lines of a log, and what could not be read.
    public static async Task<(string Text, string? Problem)> ReadAsync(string name)
    {
        if (Files.TryGetValue(name, out var path))
        {
            try
            {
                return (Clean(Tail(path)), null);
            }
            catch (FileNotFoundException)
            {
                return ("", null);
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException)
            {
                return ("", e.Message);
            }
        }
        var (code, output, errors) = await Command.RunAsync("journalctl", [.. Journal[name], "-n", $"{Kept}", "--no-pager", "-q"]);
        // Without -q journalctl would explain; this is the one case worth saying.
        var problem = code is null or not 0 ? errors.Trim()
            : output.Length == 0 && !await SeesSystemAsync() ? "Only members of the wheel or systemd-journal group see the system's messages."
            : null;
        return (Clean(output), problem);
    }

    private static async Task<bool> SeesSystemAsync()
    {
        var (_, groups, _) = await Command.RunAsync("id", "-nG");
        return groups.Split(' ', StringSplitOptions.TrimEntries).Any(g => g is "wheel" or "systemd-journal" or "adm" or "root");
    }

    // The end of a file that may be large.
    private static string Tail(string path)
    {
        using var file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
        var cut = file.Length > Bytes;
        if (cut) file.Seek(-Bytes, SeekOrigin.End);
        using var reader = new StreamReader(file, Encoding.UTF8);
        // The first line is likely half of one.
        if (cut) reader.ReadLine();
        return reader.ReadToEnd();
    }

    [GeneratedRegex(@"\x1b\[[0-9;?]*[A-Za-z]|\x1b[()][A-Z0-9]|[\x00-\x08\x0b\x0c\x0e-\x1f]")]
    private static partial Regex Codes();

    /// Without colour codes, with a progress line as it ended, and at most Kept lines.
    public static string Clean(string text)
    {
        var lines = text.TrimEnd('\r', '\n').Split('\n')
            .Select(line => line.TrimEnd('\r'))
            .Select(line => Codes().Replace(line[(line.LastIndexOf('\r') + 1)..], ""));
        return string.Join('\n', lines.TakeLast(Kept));
    }
}
