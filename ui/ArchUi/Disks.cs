namespace ArchUi;

/// Errors is -1 for a disk that is missing.
public sealed record DiskMember(string Id, string Device, long Size, long Used, string Serial, string Model, long Errors);

/// Role is system, home, storage or other. Profile is how files are kept: single, raid1 or dup.
public sealed record DiskFilesystem(string Uuid, string Label, string Mount, string Role, long Size, long Used,
    long Free, string Profile, bool Missing, List<DiskMember> Members, string Scrub, string Progress,
    List<Subvolume> Subvolumes, long Snapshots);

/// Target is where it is mounted, or empty.
public sealed record Subvolume(string Path, string Target);

public sealed record DiskMount(string Target, string Subvolume);

/// A partition, or a disk used whole. Type is what is on it, such as btrfs or swap.
public sealed record DiskPart(string Device, string Size, string Type, string Label, List<DiskMount> Mounts);

public sealed record PhysicalDisk(string Device, string Size, string Serial, string Model, List<DiskPart> Parts);

/// State is empty, used or refused; Text says what is on it, or why not.
public sealed record SpareDisk(string Device, string Size, string Serial, string Model, string State, string Text);

public sealed record DiskTask(string State, string Text);

public sealed record DiskState(List<DiskFilesystem> Filesystems, List<SpareDisk> Disks, DiskTask? Task,
    List<PhysicalDisk> Drives);

/// What a change would run, and what has to be typed to agree to it.
public sealed record DiskPlan(string What, string Device, string Hint, List<string> Steps);

/// Reads what arch-disks prints: tab-separated lines. Anything else is passed over.
public static class Disks
{
    private static List<string[]> Fields(string output) =>
        [.. output.Split('\n', StringSplitOptions.RemoveEmptyEntries).Select(l => l.TrimEnd('\r').Split('\t'))];

    private static long Number(string text) => long.TryParse(text, out var n) ? n : 0;

    public static DiskState Parse(string output)
    {
        var lines = Fields(output);
        var filesystems = lines.Where(f => f is ["fs", _, _, _, _, _, _, _, _, _]).Select(f => new DiskFilesystem(
            f[1], f[2], f[3], f[4], Number(f[5]), Number(f[6]), Number(f[7]), f[8], f[9] == "yes",
            [.. lines.Where(d => d is ["dev", _, _, _, _, _, _, _, _] && d[1] == f[1]).Select(d => new DiskMember(
                d[2], d[3], Number(d[4]), Number(d[5]), d[6], d[7], d[3] == "missing" ? -1 : Number(d[8])))],
            Scrubbed(lines.FirstOrDefault(s => s.Length >= 3 && s[0] == "scrub" && s[1] == f[1])),
            lines.FirstOrDefault(p => p is ["progress", _, _] && p[1] == f[1])?[2] ?? "",
            [.. lines.Where(v => v is ["sub", _, _, _] && v[1] == f[1]).Select(v => new Subvolume(v[2], v[3]))],
            Number(lines.FirstOrDefault(n => n is ["snapshots", _, _] && n[1] == f[1])?[2] ?? "")));
        var disks = lines.Where(f => f is ["disk", _, _, _, _, _, _])
            .Select(f => new SpareDisk(f[1], f[2], f[3], f[4], f[5], f[6]));
        var task = lines.LastOrDefault(f => f is ["task", _, _]);
        var drives = lines.Where(f => f is ["drive", _, _, _, _]).Select(f => new PhysicalDisk(f[1], f[2], f[3], f[4],
            [.. lines.Where(p => p is ["part", _, _, _, _, _] && p[1] == f[1]).Select(p => new DiskPart(p[2], p[3], p[4], p[5],
                [.. lines.Where(m => m is ["mount", _, _, _] && m[1] == p[2]).Select(m => new DiskMount(m[2], m[3]))]))]));
        return new DiskState([.. filesystems], [.. disks], task is null ? null : new DiskTask(task[1], task[2]), [.. drives]);
    }

    // "never", or when it last ran, whether it finished, and what it found.
    private static string Scrubbed(string[]? line) => line switch
    {
        [_, _, "finished", var when, var errors] => $"Last checked {when}: {errors}.",
        [_, _, var state, var when, ..] => $"Check {state}, started {when}.",
        _ => "Never checked.",
    };

    public static DiskPlan? Plan(string output)
    {
        var lines = Fields(output).Where(f => f is ["plan", _, _]).ToList();
        string One(string name) => lines.FirstOrDefault(f => f[1] == name)?[2] ?? "";
        var steps = lines.Where(f => f[1] == "step").Select(f => f[2]).ToList();
        return steps.Count == 0 ? null : new DiskPlan(One("what"), One("disk"), One("code"), steps);
    }

    /// Whether the change asks only about filesystems and disks that were listed.
    public static bool Known(DiskState state, string[] args)
    {
        bool Mount(string at) => state.Filesystems.Any(f => f.Mount == at);
        bool Free(string device) => state.Disks.Any(d => d.Device == device && d.State != "refused");
        return args switch
        {
            ["add", var device, var at] => Free(device) && Mount(at),
            ["add", var device, var at, "mirror"] => Free(device) && Mount(at),
            ["remove", var device, var at] => state.Filesystems.Any(f => f.Mount == at && f.Members.Any(m => m.Device == device)),
            ["replace", var id, var device, var at] => Free(device) && state.Filesystems.Any(f => f.Mount == at && f.Members.Any(m => m.Id == id)),
            ["mirror", var at, "on" or "off"] => Mount(at),
            ["storage" or "mount", var device, var name] => Free(device) && IsName(name),
            _ => false,
        };
    }

    public static bool IsName(string name) =>
        name.Length is > 0 and <= 32 && (char.IsAsciiLetterLower(name[0]) || char.IsAsciiDigit(name[0])) &&
        name.All(c => char.IsAsciiLetterLower(c) || char.IsAsciiDigit(c) || c is '-' or '_');
}
