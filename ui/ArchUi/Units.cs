namespace ArchUi;

/// A systemd timer. Made says it was made by arch-timer, so it can be removed here.
public sealed record TimerUnit(string Scope, string Name, string State, string Enabled, string Next, string Last, bool Made);

public sealed record ServiceUnit(string Scope, string Name, string State, string Detail, string Enabled, string Description);

/// Reads what arch-timer and arch-service list, and says which requests about them are allowed:
/// only fixed actions, and only on units that were listed.
public static class Units
{
    public const int LongestCommand = 32_000;

    private static IEnumerable<string[]> Fields(string output) =>
        output.Split('\n', StringSplitOptions.RemoveEmptyEntries).Select(l => l.TrimEnd('\r').Split('\t'));

    public static List<TimerUnit> Timers(string scope, string output) =>
        [.. Fields(output).Where(f => f is ["timer", _, _, _, _, _, _])
            .Select(f => new TimerUnit(scope, f[1], f[2], f[3], f[4], f[5], f[6] == "yes"))];

    public static List<ServiceUnit> Services(string scope, string output) =>
        [.. Fields(output).Where(f => f is ["service", _, _, _, _, _])
            .Select(f => new ServiceUnit(scope, f[1], f[2], f[3], f[4], f[5]))];

    /// [action, scope, name] of a listed service.
    public static bool ServiceRequest(string[] args, List<ServiceUnit> listed) =>
        args is ["start" or "stop" or "restart" or "enable" or "disable", var scope, var name]
        && listed.Any(s => s.Scope == scope && s.Name == name);

    /// [action, scope, name] of a listed timer. Only one made here is removed.
    public static bool TimerRequest(string[] args, List<TimerUnit> listed) =>
        args is ["run" or "enable" or "disable" or "remove", var scope, var name]
        && listed.Any(t => t.Scope == scope && t.Name == name && (t.Made || args[0] != "remove"));

    /// [scope, name, when, persist] and the command, as arch-timer takes them. Null if not a
    /// request of that shape; arch-timer checks the name and the schedule again.
    public static string[]? NewTimer(string[] args, string command) =>
        args is ["user" or "system", var name, var when, "yes" or "no"]
        && name.Length is > 0 and <= 31 && name[0] != '-' && name.All(c => char.IsAsciiLetterLower(c) || char.IsAsciiDigit(c) || c == '-')
        && (when.StartsWith("calendar:", StringComparison.Ordinal) || when.StartsWith("boot:", StringComparison.Ordinal))
        && when.Length <= 200 && !when.Any(char.IsControl)
        && command.Trim().Length > 0 && command.Length <= LongestCommand
            ? [name, when, args[3], Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes(command))]
            : null;
}
