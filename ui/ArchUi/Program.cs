using ArchUi;
using Photino.NET;

if (args.Contains("--tray")) return Tray.Run();

var page = Path.Combine(AppContext.BaseDirectory, "wwwroot", "index.html");
Bridge? bridge = null;

new PhotinoWindow()
    .SetLogVerbosity(0)
    .SetTitle("Arch Control")
    .SetUseOsDefaultSize(false)
    .SetSize(760, 820)
    .Center()
    .SetContextMenuEnabled(false)
    .SetDevToolsEnabled(false)
    .RegisterWebMessageReceivedHandler(async (sender, message) =>
    {
        bridge ??= new Bridge(((PhotinoWindow)sender!).SendWebMessage);
        await bridge.HandleAsync(message);
    })
    .Load(page)
    .WaitForClose();
return 0;
