using System.Diagnostics;

namespace ArchUi;

/// "arch-ui --tray": an icon in the tray for as long as updates are waiting.
public static class Tray
{
    // GTK keeps pointers to these, so they must not be collected.
    private static readonly List<Delegate> Handlers = [];
    private static IntPtr indicator;
    private static List<string> shown = [];
    private static Process? checking;

    public static int Run()
    {
        if (Pending.Read(Pending.Path).Count == 0) return 0;
        using var only = Lock();
        if (only is null) return 0;
        if (!Gtk.gtk_init_check(IntPtr.Zero, IntPtr.Zero)) return 1;

        var icons = Gtk.gtk_icon_theme_get_default();
        var icon = Gtk.gtk_icon_theme_has_icon(icons, "system-software-update")
            ? "system-software-update"
            : "software-update-available-symbolic";
        indicator = Gtk.app_indicator_new("arch-updates", icon, 0);
        Gtk.app_indicator_set_title(indicator, "Updates are waiting");
        Refresh();
        Gtk.app_indicator_set_status(indicator, 1);

        Gtk.Tick tick = _ => Refresh() ? 1 : 0;
        Handlers.Add(tick);
        Gtk.g_timeout_add_seconds(5, tick, IntPtr.Zero);
        Gtk.gtk_main();
        return 0;
    }

    /// Follows the state file: quits when it is gone, rebuilds the menu when it changed.
    private static bool Refresh()
    {
        var lines = Pending.Read(Pending.Path);
        if (lines.Count == 0)
        {
            // A check that is still writing may leave the file missing for a moment.
            if (checking is { HasExited: false }) return true;
            Gtk.gtk_main_quit();
            return false;
        }
        if (lines.SequenceEqual(shown)) return true;
        shown = lines;

        var menu = Gtk.gtk_menu_new();
        foreach (var line in lines) Gtk.gtk_widget_set_sensitive(Add(menu, line), 0);
        Gtk.gtk_menu_shell_append(menu, Gtk.gtk_separator_menu_item_new());
        Add(menu, "Update now", UpdateNow);
        Add(menu, "Check again", CheckAgain);
        Add(menu, "Hide until next check", () =>
        {
            File.Delete(Pending.Path);
            Gtk.gtk_main_quit();
        });
        Gtk.gtk_widget_show_all(menu);
        Gtk.app_indicator_set_menu(indicator, menu);
        return true;
    }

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

    private static void UpdateNow()
    {
        if (!Terminal.Open(Terminal.Update))
        {
            Process.Start("notify-send", ["Updates are waiting", "No terminal was found. Run arch-update."]);
        }
    }

    private static void CheckAgain()
    {
        if (checking is { HasExited: false }) return;
        checking = Process.Start("arch-check-updates");
    }

    /// Held while the icon runs, so that there is only one.
    private static FileStream? Lock()
    {
        var folder = Environment.GetEnvironmentVariable("XDG_RUNTIME_DIR") ?? Path.GetTempPath();
        try
        {
            return new FileStream(Path.Combine(folder, "arch-tray.lock"), FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None);
        }
        catch (IOException)
        {
            return null;
        }
    }
}
