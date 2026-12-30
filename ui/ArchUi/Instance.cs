namespace ArchUi;

/// One window at a time. The tray asks whether it is open, and a second start hands the screen
/// it was asked for to the window that is there.
public static class Instance
{
    /// This program, where it is installed. Not Environment.ProcessPath: that is null once an
    /// update has replaced the file under a running tray.
    public static string Self => Path.Combine(AppContext.BaseDirectory, "arch-ui");

    private static string Folder => Environment.GetEnvironmentVariable("XDG_RUNTIME_DIR") is { Length: > 0 } run
        ? run
        : Path.GetTempPath();

    private static string Lock => Path.Combine(Folder, "arch-window.lock");

    private static string Request => Path.Combine(Folder, "arch-window.show");

    /// The lock, held for as long as the window lives; null when another window has it.
    public static FileStream? TryOwn()
    {
        // A few tries: IsOpen holds the lock for a moment.
        for (var attempt = 0; attempt < 5; attempt++)
        {
            if (TryLock(Lock) is { } held) return held;
            Thread.Sleep(50);
        }
        return null;
    }

    public static bool IsOpen()
    {
        using var held = TryLock(Lock);
        return held is null;
    }

    public static FileStream? TryLock(string path)
    {
        try
        {
            return new FileStream(path, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None);
        }
        catch (IOException)
        {
            return null;
        }
    }

    /// Asks the window to come forward, on the named screen ("" for the one it shows).
    public static void Ask(string screen) => File.WriteAllText(Request, screen);

    /// What was asked, once; null when nothing was.
    public static string? Take()
    {
        try
        {
            if (!File.Exists(Request)) return null;
            var screen = File.ReadAllText(Request).Trim();
            File.Delete(Request);
            return screen;
        }
        catch (IOException)
        {
            return null;
        }
    }
}
