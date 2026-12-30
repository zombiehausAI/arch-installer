using System.Diagnostics;
using System.Text;
using System.Text.Json;

namespace ArchUi.Installer;

/// Runs the installer as root and passes its questions to the page and the answers back. It
/// decides nothing: every check and every disk operation is the installer's.
public sealed class Session(Action<string> send, IReadOnlyList<string> command)
{
    private readonly object gate = new();
    private Process? process;
    private Question? pending;
    private bool confirmed, ended;

    /// True while the installer is changing things: the window must not close then. While a
    /// question waits it may, as the installer then stops for want of an answer.
    public bool Busy
    {
        get { lock (gate) return confirmed && pending is null && !ended; }
    }

    /// "sudo -n" where it needs no password, as on a live system; else the desktop's password box.
    public static async Task<List<string>> CommandAsync(string script, IEnumerable<string> arguments)
    {
        var (code, _, _) = await Command.RunAsync("sudo", "-n", "true");
        string[] root = code == 0 ? ["sudo", "-n"] : ["pkexec"];
        return [.. root, "bash", script, "--ask-window", .. arguments];
    }

    public void Start()
    {
        if (process is not null) return;
        var start = new ProcessStartInfo(command[0], command.Skip(1))
        {
            RedirectStandardInput = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardInputEncoding = new UTF8Encoding(false),
        };
        var zones = "/usr/share/zoneinfo/zone1970.tab";
        Reply("zones", new { Zones = File.Exists(zones) ? Zones(File.ReadLines(zones)) : [] });
        process = new Process { StartInfo = start, EnableRaisingEvents = true };
        process.OutputDataReceived += (_, e) => Line(e.Data);
        process.ErrorDataReceived += (_, e) => Line(e.Data);
        process.Start();
        process.BeginOutputReadLine();
        process.BeginErrorReadLine();
        _ = EndAsync();
    }

    private async Task EndAsync()
    {
        await process!.WaitForExitAsync();
        lock (gate) (ended, pending) = (true, null);
        Reply("ended", new { Ok = process.ExitCode == 0 });
    }

    private void Line(string? line)
    {
        if (line is null) return;
        if (Question.Read(line) is { } question)
        {
            lock (gate) pending = question;
            Reply("question", question);
            return;
        }
        var plain = Question.Plain(line);
        if (plain.Length > 0) Reply("line", new { Line = plain });
    }

    /// Sends the answer to the question that is waiting. The key must be that question's, so
    /// that a late press cannot answer the next one.
    public void Answer(string? key, string? value)
    {
        lock (gate)
        {
            if (pending is null || pending.Key != key || pending.Answer(value) is not { } line) return;
            // The final go-ahead of any of the installer's flows.
            if (pending.Key == "confirm" && line == "y") confirmed = true;
            pending = null;
            process!.StandardInput.WriteLine(line);
            process.StandardInput.Flush();
        }
        Reply("answered", new { });
    }

    /// The window is closing: without input the installer stops at its next question.
    public void Stop()
    {
        if (process is { HasExited: false }) process.StandardInput.Close();
    }

    /// The names of zone1970.tab: its third column.
    public static List<string> Zones(IEnumerable<string> lines) =>
        [.. lines.Where(l => !l.StartsWith('#')).Select(l => l.Split('\t'))
            .Where(f => f.Length >= 3).Select(f => f[2]).Order(StringComparer.Ordinal)];

    private void Reply<T>(string kind, T data) =>
        send(JsonSerializer.Serialize(new { Kind = kind, Data = data }, JsonSerializerOptions.Web));
}
