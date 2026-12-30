using System.Diagnostics;
using System.Text;
using System.Text.Json;

namespace ArchUi.Installer;

/// Runs the installer as root and passes its questions to the page and the answers back. It
/// decides nothing: every check and every disk operation is the installer's. For Back it has
/// the installer start its questions over and answers again those before the one gone back to.
public sealed class Session(Action<string> send, IReadOnlyList<string> command)
{
    private sealed record Given(string Type, string Key, string Prompt, string Line, string? Choice);

    /// An answered question, as the sidebar lists it. At is what Back takes to return to it.
    public sealed record Step(int At, string Key, string Prompt, string Answer);

    /// What the installer reads as Back. A typed answer cannot hold a control character.
    public const string BackLine = "\u0018";

    private readonly object gate = new();
    private readonly List<Given> history = [];
    private readonly Queue<Given> replay = new();
    private readonly Dictionary<(string, string), Given> remembered = [];
    private Process? process;
    private Question? pending;
    private bool approved, ended;

    /// True while the installer is changing things: the window must not close then. While a
    /// question waits it may, as the installer then stops for want of an answer.
    public bool Busy
    {
        get { lock (gate) return approved && pending is null && !ended; }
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
        var zones = "/usr/share/zoneinfo/zone1970.tab";
        Reply("zones", new { Zones = File.Exists(zones) ? Zones(File.ReadLines(zones)) : [] });
        Launch();
    }

    private void Launch()
    {
        var start = new ProcessStartInfo(command[0], command.Skip(1))
        {
            RedirectStandardInput = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardInputEncoding = new UTF8Encoding(false),
        };
        var started = new Process { StartInfo = start, EnableRaisingEvents = true };
        started.OutputDataReceived += (_, e) => Line(e.Data);
        started.ErrorDataReceived += (_, e) => Line(e.Data);
        lock (gate) (process, ended) = (started, false);
        started.Start();
        started.BeginOutputReadLine();
        started.BeginErrorReadLine();
        _ = EndAsync(started);
    }

    private async Task EndAsync(Process started)
    {
        await started.WaitForExitAsync();
        bool canBack;
        List<Step> steps;
        lock (gate)
        {
            (ended, pending) = (true, null);
            replay.Clear();
            canBack = !approved && history.Count > 0;
            steps = Steps();
        }
        Reply("ended", new { Ok = started.ExitCode == 0, CanBack = canBack, Steps = steps });
    }

    private void Line(string? line)
    {
        if (line is null) return;
        if (Question.Read(line) is { } question)
        {
            Ask(question);
            return;
        }
        var plain = Question.Plain(line);
        // The go-ahead came from a config file.
        if (plain == "@@approved") lock (gate) approved = true;
        else if (plain.Length > 0) Reply("line", new { Line = plain });
    }

    private void Ask(Question question)
    {
        string? previous;
        bool canBack;
        List<Step> steps;
        lock (gate)
        {
            if (Replayed(question)) return;
            pending = question;
            canBack = !approved && history.Count > 0;
            previous = Previous(question);
            steps = Steps();
        }
        Reply("question", new
        {
            question.Type, question.Key, question.Prompt, question.Default, question.Choices,
            Previous = previous, CanBack = canBack, Steps = steps,
        });
    }

    /// A typed answer that was refused is asked again; both count as one step.
    private bool SameStep(Given first, Given next) =>
        first.Type is "text" or "multi" && (first.Key, first.Prompt) == (next.Key, next.Prompt);

    private List<Step> Steps()
    {
        var steps = new List<Step>();
        for (var i = 0; i < history.Count; i++)
        {
            var given = history[i];
            var shown = given.Type switch
            {
                "password" => "set",
                "yesno" => given.Line == "y" ? "Yes" : "No",
                _ => given.Choice ?? given.Line,
            };
            if (i > 0 && SameStep(history[i - 1], given)) steps[^1] = steps[^1] with { Answer = shown };
            else steps.Add(new Step(i, given.Key, given.Prompt, shown));
        }
        return steps;
    }

    /// Answers a question again after Back. Only the very same question gets its old answer, and
    /// a choice by its text: anything else is shown, and the rest of the old answers dropped.
    private bool Replayed(Question question)
    {
        if (!replay.TryDequeue(out var given)) return false;
        var line = given.Key != question.Key || given.Prompt != question.Prompt ? null
            : given.Choice is null ? question.Answer(given.Line)
            : question.Answer($"{question.Choices.FindIndex(c => c.Value == given.Choice) + 1}");
        if (line is null)
        {
            replay.Clear();
            return false;
        }
        history.Add(given with { Line = line });
        Write(line);
        Reply("answered", new { Approved = false });
        return true;
    }

    /// What was answered here before, to start the page with. Never a password, nor anything
    /// that says yes to losing data.
    private string? Previous(Question question)
    {
        if (question.Type is "password" or "approve" || question.Key is "confirm" or "portable_serial") return null;
        if (!remembered.TryGetValue((question.Key, question.Prompt), out var given)) return null;
        if (given.Choice is null) return given.Line;
        var index = question.Choices.FindIndex(c => c.Value == given.Choice);
        return index < 0 ? null : $"{index + 1}";
    }

    private void Write(string line)
    {
        process!.StandardInput.WriteLine(line);
        process.StandardInput.Flush();
    }

    /// Sends the answer to the question that is waiting. The key must be that question's, so
    /// that a late press cannot answer the next one.
    public void Answer(string? key, string? value)
    {
        bool go;
        lock (gate)
        {
            if (pending is null || pending.Key != key || pending.Answer(value) is not { } line) return;
            go = pending.Type == "approve" && line == "y";
            if (go) approved = true;
            else if (pending.Type != "approve" && !approved)
            {
                var choice = pending.Type == "choose" ? pending.Choices[int.Parse(line) - 1].Value : null;
                var given = new Given(pending.Type, pending.Key, pending.Prompt, line, choice);
                history.Add(given);
                remembered[(given.Key, given.Prompt)] = given;
            }
            pending = null;
            Write(line);
        }
        Reply("answered", new { Approved = go });
    }

    /// Back to an earlier step, or one step when none is named, until the plan is approved.
    /// Also after the installer stopped on an answer it could not use: then it is started again.
    public void Back(int? to = null)
    {
        bool restart;
        lock (gate)
        {
            if (approved || (pending is null && !ended)) return;
            var steps = Steps();
            if (steps.Count == 0 || (to is not null && steps.All(s => s.At != to))) return;
            var at = to ?? steps[^1].At;
            history.RemoveRange(at, history.Count - at);
            replay.Clear();
            history.ForEach(replay.Enqueue);
            history.Clear();
            restart = ended;
            pending = null;
            Reply("back", new { });
            if (!restart) Write(BackLine);
            // At once, so that a second press finds nothing to do.
            ended = false;
        }
        if (restart) Launch();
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
