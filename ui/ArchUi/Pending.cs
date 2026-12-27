namespace ArchUi;

/// What the last arch-check-updates found.
public static class Pending
{
    /// Written by arch-check-updates; gone when nothing is waiting.
    public static string Path => System.IO.Path.Combine(
        Environment.GetEnvironmentVariable("XDG_STATE_HOME") is { Length: > 0 } state
            ? state
            : System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".local", "state"),
        "arch-updates", "pending");

    /// One line per kind of update, without the "run ..." advice after the colon.
    public static List<string> Read(string path)
    {
        try
        {
            return [.. File.ReadAllLines(path).Select(l => l.Split(':')[0].Trim()).Where(l => l.Length > 0)];
        }
        catch (IOException)
        {
            return [];
        }
    }
}
