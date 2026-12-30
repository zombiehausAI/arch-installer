namespace ArchUi;

/// A disk as arch-portable lists it. Why is "ok", or why it cannot be used.
public sealed record Drive(string Device, string Size, string Model, string Serial, string Why, bool Made, bool Linux);

/// The Portable drive screen's answers, checked here and again by arch-portable-helper.
public static class Portable
{
    private static readonly string[] Allowed =
        ["mode", "disk", "portable_serial", "username", "hostname", "timezone", "desktop", "copy_network",
            "install_ui", "home_snapshots", "remove_old", "backup", "backup_folder", "bundle", "bundle_aur"];

    public static List<Drive> Parse(string output) =>
        [.. output.Split('\n').Select(l => l.TrimEnd('\r').Split('\t'))
            .Where(f => f is ["drive", _, _, _, _, _, _, _])
            .Select(f => new Drive(f[1], f[2], f[3], f[4], f[5], f[6] == "yes", f[7] == "yes"))];

    /// The lines for the helper, or why not. The drive must be one that was listed.
    public static (string? Lines, string? Error) Request(IReadOnlyList<string> answers, string passwordHash, IEnumerable<Drive> listed,
        Func<string, Bundle?>? find = null)
    {
        var values = new Dictionary<string, string>();
        foreach (var answer in answers)
        {
            var parts = answer.Split('=', 2);
            if (parts.Length != 2 || !Allowed.Contains(parts[0]) || parts[1].Any(char.IsControl))
                return (null, "That could not be sent.");
            if (parts[1].Length > 0) values[parts[0]] = parts[1];
        }
        var drive = listed.FirstOrDefault(d => d.Device == values.GetValueOrDefault("disk") && d.Why == "ok");
        if (drive is null) return (null, "Choose a drive that can be used.");
        var mode = values.GetValueOrDefault("mode");
        if (mode is not ("build" or "repair") || (mode == "repair" && !drive.Made))
            return (null, "Only a portable drive made by this installer can be repaired.");
        var typed = values.GetValueOrDefault("portable_serial", "");
        if (typed.Length < 4 || !drive.Serial.EndsWith(typed, StringComparison.OrdinalIgnoreCase))
            return (null, "Type the last 4 characters of the drive's serial number.");
        if (mode == "build" && !values.ContainsKey("username")) return (null, "Give a username.");
        if (mode == "build" && drive.Linux && !values.ContainsKey("backup"))
            return (null, "Say whether to back up the Linux that is on the drive.");
        if (!passwordHash.StartsWith("$6$", StringComparison.Ordinal)) return (null, "Give a password.");
        // The helper is given the bundle's names, never a file of this user's to read as root.
        if (values.Remove("bundle", out var name))
        {
            if (find?.Invoke(name) is not { Packages.Count: > 0 } bundle) return (null, "That bundle is not there or is empty.");
            values["bundle_packages"] = string.Join(',', bundle.Packages.Select(p => p.Aur ? $"aur:{p.Name}" : p.Name));
        }
        return (string.Concat(values.Select(v => $"{v.Key}={v.Value}\n")) + $"password_hash={passwordHash}\n", null);
    }
}
