namespace ArchUi;

public sealed record FirewallRule(string Text, string Port, string Proto, string Scope, string Action);

public sealed record FirewallService(string Name, bool On, string Scope);

/// State is on, off, missing (no ufw) or other (another firewall runs, named in Other).
public sealed record FirewallState(string State, string Other, List<FirewallRule> Rules, List<FirewallService> Services);

public sealed record Device(string Id, string Name);

public sealed record DeviceRule(string File, string Note);

public sealed record DeviceState(List<Device> Devices, List<DeviceRule> Rules);

public sealed record Country(string Code, string Name);

/// Reads what arch-firewall, arch-udev and arch-settings print: tab-separated lines. Anything
/// else in the output is passed over.
public static class SystemData
{
    private static IEnumerable<string[]> Fields(string output) =>
        output.Split('\n', StringSplitOptions.RemoveEmptyEntries).Select(l => l.TrimEnd('\r').Split('\t'));

    public static FirewallState Firewall(string output)
    {
        var lines = Fields(output).ToList();
        var state = lines.LastOrDefault(f => f is ["state", _, ..]);
        return new FirewallState(state?[1] ?? "", state is [_, _, var other] ? other : "",
            [.. lines.Where(f => f is ["rule", _, _, _, _, _]).Select(f => new FirewallRule(f[1], f[2], f[3], f[4], f[5]))],
            [.. lines.Where(f => f is ["service", _, _, _]).Select(f => new FirewallService(f[1], f[2] == "on", f[3]))]);
    }

    public static DeviceState Devices(string output)
    {
        var lines = Fields(output).ToList();
        return new DeviceState(
            [.. lines.Where(f => f is ["device", _, _]).Select(f => new Device(f[1], f[2]))],
            [.. lines.Where(f => f is ["rule", _, _]).Select(f => new DeviceRule(f[1], f[2]))]);
    }

    /// Settings by name. The mirror servers repeat, so they are returned on their own.
    public static (Dictionary<string, string> Values, List<string> Servers) Settings(string output)
    {
        var values = new Dictionary<string, string>();
        var servers = new List<string>();
        foreach (var field in Fields(output))
        {
            if (field is not [var key, var value]) continue;
            if (key == "mirrors.server") servers.Add(value);
            else values[key] = value;
        }
        return (values, servers);
    }

    /// The lines of iso3166.tab: "DE<tab>Germany".
    public static List<Country> Countries(IEnumerable<string> lines) =>
        [.. lines.Where(l => !l.StartsWith('#')).Select(l => l.Split('\t'))
            .Where(f => f.Length >= 2 && f[0].Length == 2)
            .Select(f => new Country(f[0], f[1]))
            .OrderBy(c => c.Name, StringComparer.Ordinal)];
}
