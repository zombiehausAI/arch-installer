using System.Text.Json;
using Photino.NET;

namespace ArchUi.Installer;

/// "arch-ui --installer /path/arch-install.sh ARGS": the installer's window.
public static class Window
{
    private sealed record Message(string Command, string? Key, string? Value);

    public static int Run(string script, string[] arguments)
    {
        var command = Session.CommandAsync(script, arguments).GetAwaiter().GetResult();
        Session? session = null;
        var icon = Path.Combine(AppContext.BaseDirectory, "arch-control.svg");
        var window = new PhotinoWindow()
            .SetLogVerbosity(0)
            .SetTitle("Arch Installer")
            .SetUseOsDefaultSize(false)
            .SetSize(1000, 760)
            .Center()
            .SetContextMenuEnabled(false)
            .SetDevToolsEnabled(false)
            .RegisterWebMessageReceivedHandler((sender, text) =>
            {
                var shown = (PhotinoWindow)sender!;
                session ??= new Session(shown.SendWebMessage, command);
                var message = JsonSerializer.Deserialize<Message>(text, JsonSerializerOptions.Web);
                if (message?.Command == "start") session.Start();
                else if (message?.Command == "answer") session.Answer(message.Key, message.Value);
                else if (message?.Command == "back") session.Back(int.TryParse(message.Value, out var at) ? at : null);
                else if (message?.Command == "close" && !session.Busy) shown.Close();
            })
            // Returning true keeps the window open while the system is being installed.
            .RegisterWindowClosingHandler((_, _) =>
            {
                if (session?.Busy == true) return true;
                session?.Stop();
                return false;
            });
        if (File.Exists(icon)) window.SetIconFile(icon);
        window.Load(Path.Combine(AppContext.BaseDirectory, "wwwroot", "installer.html")).WaitForClose();
        return 0;
    }
}
