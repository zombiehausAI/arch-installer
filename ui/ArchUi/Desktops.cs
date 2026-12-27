namespace ArchUi;

public sealed record Desktop(string Name, bool Installed, bool Current);

public sealed record DesktopReport(List<Desktop> Desktops, string? Error);

/// The desktops arch-desktop knows, from "arch-desktop status".
public static class Desktops
{
    public static async Task<DesktopReport> ListAsync()
    {
        var (code, output, errors) = await Command.RunAsync("arch-desktop", "status");
        var desktops = Parse(output);
        return code == 0 && desktops.Count > 0
            ? new DesktopReport(desktops, null)
            : new DesktopReport([], $"Could not list the desktops. {errors.Trim()}");
    }

    public static List<Desktop> Parse(string output) =>
        [.. Command.Lines(output)
            .Select(l => l.Split('\t'))
            .Where(f => f.Length == 3)
            .Select(f => new Desktop(f[0], f[1] == "yes", f[2] == "yes"))];

    /// The terminal script for a listed desktop: add it, or remove it. Null for anything else,
    /// and for the desktop in use, which cannot be removed from inside itself.
    public static string? Script(string? name, IEnumerable<Desktop> known) =>
        known.FirstOrDefault(d => d.Name == name) switch
        {
            null => null,
            { Installed: false } => Terminal.AddDesktop,
            { Current: false } => Terminal.RemoveDesktop,
            _ => null,
        };
}
