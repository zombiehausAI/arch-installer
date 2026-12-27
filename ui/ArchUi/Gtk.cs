using System.Runtime.InteropServices;

namespace ArchUi;

/// The few GTK 3 and AppIndicator calls the tray icon needs. Photino has no tray support.
internal static partial class Gtk
{
    private const string Lib = "libgtk-3.so.0";
    private const string Indicator = "libayatana-appindicator3.so.1";

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    public delegate void Activated(IntPtr item, IntPtr data);

    /// A GLib source: 1 to be called again, 0 to stop. (gboolean is an int.)
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    public delegate int Tick(IntPtr data);

    [LibraryImport(Lib)]
    [return: MarshalAs(UnmanagedType.I4)]
    public static partial bool gtk_init_check(IntPtr argc, IntPtr argv);

    [LibraryImport(Lib)] public static partial void gtk_main();
    [LibraryImport(Lib)] public static partial void gtk_main_quit();
    [LibraryImport(Lib)] public static partial IntPtr gtk_menu_new();
    [LibraryImport(Lib, StringMarshalling = StringMarshalling.Utf8)] public static partial IntPtr gtk_menu_item_new_with_label(string label);
    [LibraryImport(Lib)] public static partial IntPtr gtk_separator_menu_item_new();
    [LibraryImport(Lib)] public static partial void gtk_menu_shell_append(IntPtr menu, IntPtr item);
    [LibraryImport(Lib)] public static partial void gtk_widget_set_sensitive(IntPtr widget, int sensitive);
    [LibraryImport(Lib)] public static partial void gtk_widget_show_all(IntPtr widget);
    [LibraryImport(Lib)] private static partial IntPtr gtk_window_list_toplevels();
    [LibraryImport(Lib)] private static partial int gtk_widget_get_visible(IntPtr widget);
    [LibraryImport(Lib)] private static partial void gtk_window_present(IntPtr window);
    [LibraryImport("libglib-2.0.so.0")] private static partial void g_list_free(IntPtr list);

    /// Brings the app's window forward, or has the desktop mark it as asking for attention.
    public static void Present()
    {
        var list = gtk_window_list_toplevels();
        // A GList node is { data, next, previous }.
        for (var node = list; node != IntPtr.Zero; node = Marshal.ReadIntPtr(node, IntPtr.Size))
        {
            var window = Marshal.ReadIntPtr(node);
            if (gtk_widget_get_visible(window) != 0) gtk_window_present(window);
        }
        g_list_free(list);
    }

    [LibraryImport("libgobject-2.0.so.0", StringMarshalling = StringMarshalling.Utf8)]
    public static partial ulong g_signal_connect_data(IntPtr instance, string signal, Activated handler, IntPtr data, IntPtr destroy, int flags);

    [LibraryImport("libglib-2.0.so.0")]
    public static partial uint g_timeout_add_seconds(uint seconds, Tick tick, IntPtr data);

    [LibraryImport(Indicator, StringMarshalling = StringMarshalling.Utf8)]
    public static partial IntPtr app_indicator_new(string id, string icon, int category);

    [LibraryImport(Indicator, StringMarshalling = StringMarshalling.Utf8)] public static partial void app_indicator_set_icon_theme_path(IntPtr indicator, string path);
    [LibraryImport(Indicator)] public static partial void app_indicator_set_status(IntPtr indicator, int status);
    [LibraryImport(Indicator)] public static partial void app_indicator_set_menu(IntPtr indicator, IntPtr menu);
    [LibraryImport(Indicator, StringMarshalling = StringMarshalling.Utf8)] public static partial void app_indicator_set_title(IntPtr indicator, string title);
}
