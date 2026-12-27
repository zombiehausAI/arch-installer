using System.Diagnostics;
using ArchUi;
using Photino.NET;

if (args.Contains("--tray")) return Tray.Run();

// "--screen updates" opens on that screen.
var screen = args is ["--screen", var asked] ? asked : "";
using var only = Instance.TryOwn();
Instance.Ask(screen);
// A window is open already: it takes the request from here.
if (only is null) return 0;
// The tray icon stays while the window is open; a second one ends at once.
try
{
    Process.Start(Environment.ProcessPath!, ["--tray"]);
}
catch (System.ComponentModel.Win32Exception e)
{
    Console.Error.WriteLine($"arch-ui: no tray icon: {e.Message}");
}
Timer? watch = null;

var page = Path.Combine(AppContext.BaseDirectory, "wwwroot", "index.html");
Bridge? bridge = null;

// The Arch logo comes with every Arch system (the filesystem package).
const string Logo = "/usr/share/pixmaps/archlinux-logo.png";

var window = new PhotinoWindow()
    .SetLogVerbosity(0)
    .SetTitle("Arch Control")
    .SetUseOsDefaultSize(false)
    .SetSize(1200, 860)
    .Center()
    .SetContextMenuEnabled(false)
    .SetDevToolsEnabled(false)
    .RegisterWebMessageReceivedHandler(async (sender, message) =>
    {
        bridge ??= new Bridge(((PhotinoWindow)sender!).SendWebMessage);
        // The first message says the page is there to be told things.
        watch ??= new Timer(_ =>
        {
            if (Instance.Take() is not { } wanted) return;
            var open = (PhotinoWindow)sender!;
            open.Invoke(() =>
            {
                open.SetMinimized(false);
                Gtk.Present();
            });
            bridge.Show(wanted);
        }, null, 0, 500);
        await bridge.HandleAsync(message);
    })
    // Returning true keeps the window open while packages are being changed.
    .RegisterWindowClosingHandler((_, _) => bridge?.Applying == true);
if (File.Exists(Logo)) window.SetIconFile(Logo);
window.Load(page).WaitForClose();
watch?.Dispose();
return 0;
