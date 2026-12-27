using System.Diagnostics;

namespace ArchUi;

/// Anything that changes the system runs in a terminal, where the user sees it and answers
/// the password and pacman questions. The window stays open afterwards.
public static class Terminal
{
    private const string Wait = "\nread -rp \"Press Enter to close. \"";

    /// arch-update shows the news and asks first.
    public const string Update = """
        arch-update
        if grep -q arch-tools "${XDG_STATE_HOME:-$HOME/.local/state}/arch-updates/pending" 2>/dev/null; then
            arch-tools update
        fi
        arch-check-updates
        """ + Wait;

    /// The app names arrive as $1, never as part of the script.
    public const string Install = "arch-apps --only \"$1\"" + Wait;

    /// arch-apps lists what will be uninstalled and asks before doing it.
    public const string Remove = "arch-apps --remove \"$1\"" + Wait;

    /// arch-desktop says what it will do and asks first.
    public const string AddDesktop = "arch-desktop add \"$1\"" + Wait;

    public const string RemoveDesktop = "arch-desktop remove \"$1\"" + Wait;

    // The terminals of the installer's desktops, each with what goes before the command.
    private static readonly (string Name, string Separator)[] Known =
    [
        ("konsole", "-e"), ("kgx", "--"), ("cosmic-term", "--"), ("xfce4-terminal", "-x"),
        ("gnome-terminal", "--"), ("mate-terminal", "-x"), ("qterminal", "-e"), ("kitty", "--"),
    ];

    /// The first terminal that exists, with its arguments; null when there is none.
    public static (string File, string[] Arguments)? Find(Func<string, bool> exists, string script, params string[] values)
    {
        foreach (var (name, separator) in Known)
        {
            var file = $"/usr/bin/{name}";
            if (exists(file)) return (file, [separator, "bash", "-c", script, "arch-ui", .. values]);
        }
        return null;
    }

    /// False when no terminal was found.
    public static bool Open(string script, params string[] values)
    {
        if (Find(File.Exists, script, values) is not var (file, arguments)) return false;
        Process.Start(file, arguments);
        return true;
    }
}
