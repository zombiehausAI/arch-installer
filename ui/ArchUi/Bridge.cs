using System.Diagnostics;
using System.Text.Json;

namespace ArchUi;

public sealed record Request(string Command, string[]? Apps, string? Link, string? Desktop);

/// Answers the page. It can ask for these things only, and nothing it sends reaches a
/// command line or a browser unless this side had listed it first.
public sealed class Bridge(Action<string> send)
{
    private readonly HashSet<string> busy = [];
    private List<App> apps = [];
    private List<News> news = [];
    private List<Desktop> desktops = [];

    public async Task HandleAsync(string message)
    {
        Request? request = null;
        try
        {
            request = JsonSerializer.Deserialize<Request>(message, JsonSerializerOptions.Web);
            if (request is null || !busy.Add(request.Command)) return;
            switch (request.Command)
            {
                case "doctor":
                    Reply("doctor", await Doctor.RunAsync());
                    break;
                case "updates":
                    var updates = await Updates.CheckAsync();
                    news = updates.News;
                    Reply("updates", updates);
                    break;
                case "apps":
                    var list = await Apps.ListAsync();
                    apps = list.Apps;
                    Reply("apps", list);
                    break;
                case "desktops":
                    var found = await Desktops.ListAsync();
                    desktops = found.Desktops;
                    Reply("desktops", found);
                    break;
                case "desktop":
                    // "kde", "gnome", ...: arch-desktop takes the first word of the name.
                    if (Desktops.Script(request.Desktop, desktops) is { } script)
                        Open(script, request.Desktop!.Split(' ')[0]);
                    break;
                case "update":
                    Open(Terminal.Update);
                    break;
                case "install":
                    var names = Apps.Installable(request.Apps ?? [], apps);
                    if (names.Length > 0) Open(Terminal.Install, string.Join(',', names));
                    break;
                case "remove":
                    var gone = Apps.Removable(request.Apps ?? [], apps);
                    if (gone.Length > 0) Open(Terminal.Remove, string.Join(',', gone));
                    break;
                case "news" when news.Any(n => n.Link == request.Link && n.Link.Length > 0):
                    Process.Start("xdg-open", [request.Link!]);
                    break;
            }
        }
        catch (Exception e)
        {
            // An exception here would end the app.
            Reply("error", new { Error = e.Message });
        }
        finally
        {
            if (request is not null) busy.Remove(request.Command);
        }
    }

    private void Open(string script, params string[] values)
    {
        if (!Terminal.Open(script, values)) Reply("error", new { Error = "No terminal was found." });
    }

    private void Reply<T>(string kind, T data) =>
        send(JsonSerializer.Serialize(new { Kind = kind, Data = data }, JsonSerializerOptions.Web));
}
