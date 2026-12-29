namespace ArchUi;

/// Removing apps, adding or removing a desktop, and updating the helper commands: what it would
/// do is shown (by the command, or as the Text here), and the root helper carries out exactly the
/// request that was shown.
public sealed record ScriptTask(string Title, string[] Preview, string[] Request, string? Text = null)
{
    private const string Untouched = "\n\nPackages and system settings are not changed.";

    /// "update", or the channel to switch to.
    public static ScriptTask? Tools(string? what) => what switch
    {
        "update" => new("Update the Arch tools", [], ["tools", "update"],
            "Downloads the newest release of your channel, checks it, and installs the helper commands and Arch Control from it." + Untouched),
        "development" => new("Switch to test builds", [], ["tools", "development"],
            "Installs the newest development build of the helper commands and Arch Control. Test builds are unfinished and can break." + Untouched),
        "stable" => new("Switch to stable releases", [], ["tools", "stable"],
            "Installs the latest stable release of the helper commands and Arch Control. It can be older than what you have, "
            + "and may have no channel choice in this window. To come back, run in a terminal: arch-channel development" + Untouched),
        _ => null,
    };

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
    public const string Outdated = "The helper commands are older than this app. Update them on the Updates screen.";

    public static bool Previews(string command, string folder = "/usr/local/bin") => Has(command, "--preview", folder);

    /// Whether the installed helper knows an option.
    public static bool Has(string command, string option, string folder = "/usr/local/bin")
    {
        var path = Path.Combine(folder, command);
        return File.Exists(path) && File.ReadAllText(path).Contains(option, StringComparison.Ordinal);
    }
}
