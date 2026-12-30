using System.Diagnostics;

namespace ArchUi;

/// "arch-ui --tray": an icon in the tray while the window is open or updates are waiting.
public static class Tray
{
    // GTK keeps pointers to these, so they must not be collected.
    private static readonly List<Delegate> Handlers = [];
    private static IntPtr indicator;
    private static string? shown;
    private static Process? checking;
    private static string started = "";
    private static string seen = "";
    private static bool replaced;

    public static int Run()
    {
        if (Pending.Read(Pending.Path).Count == 0 && !Instance.IsOpen()) return 0;
        using var only = Lock();
        if (only is null) return 0;
        if (!Gtk.gtk_init_check(IntPtr.Zero, IntPtr.Zero)) return 1;

        started = seen = Installed();
        indicator = Gtk.app_indicator_new("arch-updates", "arch-control", 0);
        Refresh();
        Gtk.app_indicator_set_status(indicator, 1);

        Gtk.Tick tick = _ => Refresh() ? 1 : 0;
        Handlers.Add(tick);
        Gtk.g_timeout_add_seconds(5, tick, IntPtr.Zero);
        Gtk.gtk_main();
        if (replaced)
        {
            // The new one needs the lock.
            only.Dispose();
            Try(() => Process.Start(Instance.Self, ["--tray"]));
        }
        return 0;
    }

    private static string Installed()
    {
        try
        {
            return File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "VERSION")).Trim();
        }
        catch (IOException)
        {
            return "";
        }
    }

    // True once another version has been in place for two looks, so that it is all there.
    private static bool Updated()
    {
        var now = Installed();
        var settled = now.Length > 0 && now != started && now == seen;
        seen = now;
        return settled;
    }

    /// Follows the state file and the window: quits when there is neither, and rebuilds the
    /// menu when the updates changed.
    private static bool Refresh()
    {
        if (Updated())
        {
            replaced = true;
            Gtk.gtk_main_quit();
            return false;
        }
        var lines = Pending.Read(Pending.Path);
        // A check that is still writing may leave the file missing for a moment.
        if (lines.Count == 0 && !Instance.IsOpen() && checking is not { HasExited: false })
        {
            Gtk.gtk_main_quit();
            return false;
        }
        var key = string.Join('\n', lines);
        if (key == shown) return true;
        shown = key;

        Gtk.app_indicator_set_title(indicator, lines.Count > 0 ? "Updates are waiting" : "Arch Control");
        var menu = Gtk.gtk_menu_new();
        Add(menu, "Open Arch Control", () => Open());
        if (lines.Count > 0)
        {
            Gtk.gtk_menu_shell_append(menu, Gtk.gtk_separator_menu_item_new());
            foreach (var line in lines) Gtk.gtk_widget_set_sensitive(Add(menu, line), 0);
            Add(menu, "Update now", () => Open("--screen", "updates"));
        }
        Gtk.gtk_menu_shell_append(menu, Gtk.gtk_separator_menu_item_new());
        Add(menu, "Check for updates", CheckAgain);
        if (lines.Count > 0) Add(menu, "Hide until next check", () => File.Delete(Pending.Path));
        Gtk.gtk_widget_show_all(menu);
        Gtk.app_indicator_set_menu(indicator, menu);
        return true;
    }

    // A second start hands this to the window that is open already.
    private static void Open(params string[] arguments) => Process.Start(Instance.Self, arguments);

    private static IntPtr Add(IntPtr menu, string label, Action? action = null)
    {
        var item = Gtk.gtk_menu_item_new_with_label(label);
        if (action is not null)
        {
            Gtk.Activated handler = (_, _) => Try(action);
            Handlers.Add(handler);
            Gtk.g_signal_connect_data(item, "activate", handler, IntPtr.Zero, IntPtr.Zero, 0);
        }
        Gtk.gtk_menu_shell_append(menu, item);
        return item;
    }

    // An exception must not pass back into GTK: it would end the process.
    private static void Try(Action action)
    {
        try
        {
            action();
        }
        catch (Exception e)
        {
            Console.Error.WriteLine($"arch-ui: {e.Message}");
        }
    }

    private static void CheckAgain()
    {
        if (checking is { HasExited: false }) return;
        checking = Process.Start("arch-check-updates");
    }

    /// Held while the icon runs, so that there is only one.
    private static FileStream? Lock() => Instance.TryLock(Path.Combine(
        Environment.GetEnvironmentVariable("XDG_RUNTIME_DIR") ?? Path.GetTempPath(), "arch-tray.lock"));
}
