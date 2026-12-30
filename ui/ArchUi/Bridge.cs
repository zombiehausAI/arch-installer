using System.Diagnostics;
using System.Text.Json;
using ArchUi.Packages;

namespace ArchUi;

public sealed record Request(string Command, string[]? Apps, string? Link, string? Desktop,
    string? Term, string? Name, bool Aur, string[]? Install, string[]? InstallAur, string[]? Remove, bool Upgrade, bool Refresh, string[]? Setup = null, string? Every = null,
    string? Bundle = null, bool Drop = false, string? Choice = null, string? Tools = null,
    string[]? Args = null);

/// Answers the page. It can ask for these things only, and nothing it sends reaches a
/// command line or a browser unless this side had listed it first.
public sealed partial class Bridge(Action<string> send)
{
    private readonly HashSet<string> busy = [];
    // Pages of the packages looked at: the only addresses the page can have opened.
    private readonly HashSet<string> links = [];
    private List<App> apps = [];
    private List<News> news = [];
    private List<Desktop> desktops = [];
    private Plan? plan;
    private readonly Bundles bundles = Bundles.ForUser();
    // For the bundle the plan is about: what it will bring in, and whether it goes afterwards.
    private (string Name, List<string> Missing, bool Drop)? bundled;
    private ScriptTask? task;

    /// Closes the window, so that the updated app can open in its place.
    public Action? Restart { get; set; }

    /// True while packages are being changed: the window must not close then.
    public bool Applying { get; private set; }

    public async Task HandleAsync(string message)
    {
        Request? request = null;
        var mine = false;
        var key = "";
        try
        {
            request = JsonSerializer.Deserialize<Request>(message, JsonSerializerOptions.Web);
            if (request is null) return;
            // Looking up one package never drops the request for the next one.
            key = request.Command == "details" ? $"details {request.Name}" : request.Command;
            lock (busy) mine = busy.Add(key);
            if (!mine) return;
            // Nothing else starts while the system is being changed.
            if (Applying) return;
            if (await HandleSystemAsync(request) || await HandleDisksAsync(request) || await HandleLogsAsync(request) || await HandleUnitsAsync(request) || await HandleImportAsync(request)) return;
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
                case "every":
                    Reply("every", new { Every = await Updates.EveryAsync(request.Every) });
                    break;
                case "bundles":
                    var (report, listed, found) = await Curated.LoadAsync(bundles);
                    (apps, desktops) = (listed, found);
                    Reply("bundles", report);
                    break;
                case "bundlesave":
                    var chosen = (request.Install ?? []).Select(n => new BundlePackage(n, false))
                        .Concat((request.InstallAur ?? []).Select(n => new BundlePackage(n, true)));
                    // Creating never changes a bundle that is already there.
                    var taken = request.Choice == "create" && bundles.Find(request.Name) is not null;
                    var saved = !taken && bundles.Save(request.Name, chosen);
                    Reply("bundlesaved", new { request.Name, Error = saved ? null : taken
                        ? $"There is already a bundle named {request.Name}. Use Add to bundle."
                        : "A name is letters, numbers, spaces and . _ + -, up to 40." });
                    break;
                case "bundledelete":
                    Reply("bundledeleted", new { Error = await DeleteBundleAsync(request.Name, request.Choice) });
                    break;
                case "bundlefolder":
                    Directory.CreateDirectory(bundles.Folder);
                    Process.Start("xdg-open", [bundles.Folder]);
                    break;
                case "catalog":
                    var (entries, problem) = await Catalog.LoadAsync(request.Refresh);
                    // The repositories enabled in pacman.conf, in its order; the AUR is one more.
                    var (_, repos, _) = await Command.RunAsync("pacman-conf", "--repo-list");
                    Reply("catalog", new { Entries = entries, Error = problem, Repos = Command.Lines(repos).Concat(Aur.Off ? [] : ["AUR"]) });
                    break;
                case "aurlist":
                    await SendAurAsync(request.Refresh);
                    break;
                case "details":
                    Details? details = null;
                    try
                    {
                        details = await Repo.DetailsAsync(request.Name ?? "", request.Aur);
                    }
                    catch (Exception e) when (e is HttpRequestException or TaskCanceledException or JsonException)
                    {
                        // Answered below, so that the pane does not stay "Looking".
                    }
                    if (details is null)
                    {
                        details = new Details(request.Name ?? "", "", false, [new("Description", "No details could be loaded.")], [], []);
                    }
                    else
                    {
                        lock (busy) links.UnionWith(details.Links);
                    }
                    Reply("details", details);
                    break;
                case "plan":
                    plan = null;
                    task = null;
                    var made = await Planner.PlanAsync(request.Install ?? [], request.InstallAur ?? [], request.Remove ?? [], request.Upgrade);
                    // Only listed, not yet installed apps are set up.
                    made = made with { Setup = [.. Apps.Installable(request.Setup ?? [], apps)] };
                    plan = made.Error is null ? made : null;
                    bundled = null;
                    if (bundles.Find(request.Bundle) is { } bundle)
                    {
                        var have = await Curated.InstalledAsync();
                        bundled = (bundle.Name, [.. bundle.Packages.Select(p => p.Name).Where(n => !have.Contains(n))], request.Drop);
                    }
                    Reply("plan", made);
                    break;
                case "apply" when plan is not null:
                    // Exactly the plan that was shown; the page only says "go".
                    var doing = plan;
                    plan = null;
                    var failure = await ChangeAsync(() => Applier.ApplyAsync(doing, line => Reply("log", new { Line = line })));
                    if (failure is null) await RememberBundleAsync();
                    Reply("applied", new { Error = failure });
                    // Clears the update notice and the tray's list once nothing is waiting.
                    if (File.Exists("/usr/local/bin/arch-check-updates")) _ = Command.RunAsync("arch-check-updates");
                    break;
                case "open" when request.Link is { } wanted && links.Contains(wanted):
                    Process.Start("xdg-open", [wanted]);
                    break;
                case "restart":
                    // After the tools were updated. The new window starts once this one is gone.
                    Process.Start("sh", ["-c", "sleep 1; exec /usr/local/bin/arch-ui --screen updates"]);
                    Restart?.Invoke();
                    break;
                case "apppackages":
                    var asked = Apps.Installable(request.Apps ?? [], apps);
                    if (asked.Length == 0) break;
                    if (!Helpers.Previews("arch-apps"))
                    {
                        Reply("apppackages", new { Apps = asked, Packages = Array.Empty<Needed>(), Error = Helpers.Outdated });
                        break;
                    }
                    var (needed, packages, why) = await Command.RunAsync("arch-apps", "--packages", string.Join(',', asked));
                    Reply("apppackages", new
                    {
                        Apps = asked,
                        Packages = Apps.ParsePackages(packages),
                        Error = needed == 0 ? null : $"Could not work out what to install. {why.Trim()}",
                    });
                    break;
                case "task":
                    await PreviewAsync(request.Tools is { } what
                        ? ScriptTask.Tools(what)
                        : request.Desktop is { } desktop
                        ? ScriptTask.Desktop(desktop, desktops)
                        : ScriptTask.RemoveApps(Apps.Removable(request.Apps ?? [], apps)));
                    break;
                case "runtask" when task is not null:
                    await RunAsync(task);
                    break;
                case "news" when news.Any(n => n.Link == request.Link && n.Link.Length > 0):
                    Process.Start("xdg-open", [request.Link!]);
                    break;
            }
        }
        catch (Exception e)
        {
            // An exception here would end the app.
            // The package screen waits for its list, so it is told apart from other failures.
            Reply(request?.Command == "catalog" ? "catalogfailed" : "error", new { Error = e.Message });
        }
        finally
        {
            if (mine)
            {
                lock (busy) busy.Remove(key);
            }
        }
    }

    // Only what a bundle itself installed is ever offered for removal, so that is noted.
    private async Task RememberBundleAsync()
    {
        if (bundled is not var (name, missing, drop)) return;
        bundled = null;
        if (drop) bundles.Delete(name);
        else bundles.Record(name, missing.Intersect(await Curated.InstalledAsync()));
    }

    // "release" marks what the bundle installed as dependencies, so pacman counts it as unused.
    private async Task<string?> DeleteBundleAsync(string? name, string? choice)
    {
        if (choice is not ("keep" or "release") || bundles.Find(name) is null) return "No such bundle.";
        if (choice == "release")
        {
            var (report, _, _) = await Curated.LoadAsync(bundles);
            var ours = report.Mine.FirstOrDefault(b => b.Name == name)?.Removable ?? [];
            if (ours.Count > 0)
            {
                var failure = await ChangeAsync(async () =>
                    await Applier.RootAsync(line => Reply("log", new { Line = line }), ["asdeps", .. ours]) ? null : "The packages were not marked, so the bundle was kept.");
                if (failure is not null) return failure;
            }
        }
        bundles.Delete(name);
        return null;
    }

    private async Task PreviewAsync(ScriptTask? wanted)
    {
        task = null;
        plan = null;
        if (wanted is null) return;
        if (wanted.Text is not null)
        {
            task = wanted;
            Reply("task", new { wanted.Title, wanted.Text, Ready = true, News = new List<News>() });
            return;
        }
        if (!Helpers.Previews(wanted.Preview[0]))
        {
            Reply("task", new { wanted.Title, Text = Helpers.Outdated, Ready = false, News = new List<News>() });
            return;
        }
        var (code, output, errors) = await Command.RunAsync(wanted.Preview[0], wanted.Preview[1..]);
        if (code == 0) task = wanted;
        // Adding a desktop updates the whole system, so the news belongs with it.
        var latest = wanted.Request is ["desktop", "add", ..] ? await Updates.NewsAsync() ?? [] : [];
        Reply("task", new { wanted.Title, Text = $"{output}{errors}".Trim(), Ready = code == 0, News = latest });
    }

    /// Changes the system, refusing every other request until it is done. It is over before the
    /// page hears of it: the page asks for fresh lists at once, and those must not be refused.
    public async Task<string?> ChangeAsync(Func<Task<string?>> change)
    {
        Applying = true;
        try
        {
            return await change();
        }
        catch (Exception e)
        {
            return e.Message;
        }
        finally
        {
            Applying = false;
        }
    }

    private async Task RunAsync(ScriptTask doing)
    {
        task = null;
        var failure = await ChangeAsync(async () =>
            await Applier.RootAsync(line => Reply("tasklog", new { Line = line }), doing.Request) ? null : "It failed.");
        Reply("taskdone", new { Error = failure, Restart = failure is null && doing.Request[0] == "tools" });
        if (File.Exists("/usr/local/bin/arch-check-updates")) _ = Command.RunAsync("arch-check-updates");
    }

    // The whole AUR as [name, version, description, votes, category], in pieces the window can take.
    private async Task SendAurAsync(bool refresh)
    {
        try
        {
            var all = await Aur.AllAsync(refresh);
            var categories = Categories.Load();
            foreach (var piece in all.Chunk(10_000))
            {
                Reply("aur", new { Rows = piece.Select(p => new object[] { p.Name, p.Version, p.Description ?? "", p.NumVotes,
                    Categories.ForAur(p.Name, p.Keywords, categories) }), Done = false, Error = (string?)null });
            }
            Reply("aur", new { Rows = Array.Empty<object[]>(), Done = true, Error = (string?)null });
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or JsonException or IOException or InvalidDataException)
        {
            Reply("aur", new { Rows = Array.Empty<object[]>(), Done = true, Error = "The AUR list could not be loaded." });
        }
    }

    // Photino passes each message to the window's thread, so this needs no lock of its own.
    /// Tells the page to change to a screen, when the tray asked for one.
    public void Show(string screen)
    {
        if (screen.Length > 0) Reply("show", new { Screen = screen });
    }

    private void Reply<T>(string kind, T data) =>
        send(JsonSerializer.Serialize(new { Kind = kind, Data = data }, JsonSerializerOptions.Web));
}
