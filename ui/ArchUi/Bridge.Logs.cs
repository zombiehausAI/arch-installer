namespace ArchUi;

/// The Logs page. It only reads, so it needs no password.
public sealed partial class Bridge
{
    // What the page shows, which is what Save writes.
    private (string Name, string Text) log = ("", "");

    private async Task<bool> HandleLogsAsync(Request request)
    {
        switch (request.Command)
        {
            case "logs":
                var name = request.Name is { } asked && Logs.Known(asked) ? asked : "system";
                var (text, problem) = await Logs.ReadAsync(name);
                log = (name, text);
                Reply("logs", new { Name = name, Text = text, Error = problem });
                break;
            case "logsave" when log.Text.Length > 0:
                // Before anything is awaited: the dialog belongs to the window's thread.
                if (PickSave?.Invoke($"arch-{log.Name}.log") is { Length: > 0 } path)
                {
                    await File.WriteAllTextAsync(path, log.Text + "\n");
                }
                break;
            default:
                return false;
        }
        return true;
    }
}
