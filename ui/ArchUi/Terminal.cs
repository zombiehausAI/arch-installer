using System.Diagnostics;

namespace ArchUi;

/// For what still runs in a terminal (updating the helper commands), where the user sees it and
/// answers the password question. The window stays open afterwards.
public static class Terminal
{
    private const string Wait = "\nread -rp \"Press Enter to close. \"";

    /// arch-tools asks for the password itself.
    public const string Tools = "arch-tools update\narch-check-updates" + Wait;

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
