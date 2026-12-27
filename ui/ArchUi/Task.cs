namespace ArchUi;

/// Removing apps, and adding or removing a desktop: the helper command shows what it would do,
/// and the root helper carries out exactly the request that was shown.
public sealed record ScriptTask(string Title, string[] Preview, string[] Request)
{
    public static ScriptTask? RemoveApps(string[] names) => names.Length == 0 ? null : new ScriptTask(
        $"Remove {string.Join(", ", names)}",
        ["arch-apps", "--remove", string.Join(',', names), "--preview"],
        ["apps-remove", string.Join(',', names)]);

    public static ScriptTask? Desktop(string? name, IEnumerable<ArchUi.Desktop> known) =>
        Desktops.Task(name, known) is not var (action, id) ? null : new ScriptTask(
            $"{(action == "add" ? "Add" : "Remove")} {name}",
            ["arch-desktop", action, id, "--preview"],
            ["desktop", action, id]);
}

/// Older helper commands know no preview: they would call sudo, which cannot ask for a password
/// here, and each such try counts as a wrong password until the account is locked for a while.
public static class Helpers
{
    public const string Outdated = "The helper commands are older than this app. Run: arch-tools update";

    public static bool Previews(string command, string folder = "/usr/local/bin") => Has(command, "--preview", folder);

    /// Whether the installed helper knows an option.
    public static bool Has(string command, string option, string folder = "/usr/local/bin")
    {
        var path = Path.Combine(folder, command);
        return File.Exists(path) && File.ReadAllText(path).Contains(option, StringComparison.Ordinal);
    }
}
