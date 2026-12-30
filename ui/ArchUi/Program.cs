using System.Diagnostics;
using ArchUi;
using Photino.NET;

// The installer's window, started by "arch-install.sh --gui" from a folder of its own.
if (args is ["--installer", var script, .. var passed]) return ArchUi.Installer.Window.Run(script, passed);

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

// Arch Control's own icon, not the Arch logo: this is not an official Arch project.
var icon = Path.Combine(AppContext.BaseDirectory, "arch-control.svg");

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
        if (bridge is null)
        {
            var shown = (PhotinoWindow)sender!;
            bridge = new Bridge(shown.SendWebMessage)
            {
                Restart = () => shown.Invoke(shown.Close),
                PickFile = () => shown.ShowOpenFile("Choose a program").FirstOrDefault(),
                PickSave = name => shown.ShowSaveFile("Save the bundle", Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), name)),
            };
        }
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
if (File.Exists(icon)) window.SetIconFile(icon);
window.Load(page).WaitForClose();
watch?.Dispose();
return 0;
