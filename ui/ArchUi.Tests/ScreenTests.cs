using ArchUi;

public class ScreenTests
{
    [Fact]
    public void ReadsWhatArchToolsSays()
    {
        var state = Updates.ParseTools("Channel:         development\nInstalled tools: 2.0.0-dev-05\nLatest release:  2.0.0-dev-06\nUpdate available. Run: arch-tools update\n", "development");
        Assert.Equal(new ToolsState("2.0.0-dev-05", "2.0.0-dev-06", "development", true), state);
    }

    [Fact]
    public void OnlyFixedToolRequestsAreMade()
    {
        Assert.Equal(["tools", "update"], ScriptTask.Tools("update")!.Request);
        Assert.Equal(["tools", "stable"], ScriptTask.Tools("stable")!.Request);
        Assert.Null(ScriptTask.Tools("nightly"));
    }

    // A request that arrives while Applying is dropped, so it has to be over when the page is told.
    [Fact]
    public async Task ChangingIsOverBeforeTheResultIsReported()
    {
        var bridge = new Bridge(_ => { });
        Assert.Null(await bridge.ChangeAsync(() => Task.FromResult<string?>(bridge.Applying ? null : "not marked busy")));
        Assert.False(bridge.Applying);
        Assert.Equal("boom", await bridge.ChangeAsync(() => throw new InvalidOperationException("boom")));
        Assert.False(bridge.Applying);
    }

    [Fact]
    public void ReadsPackageLines()
    {
        var package = Assert.Single(Updates.Parse("linux 7.1-1 -> 7.2-1\nnoise\n", "Arch"));
        Assert.Equal(new Package("linux", "7.1-1", "7.2-1", "Arch"), package);
    }

    [Fact]
    public void ReadsNewsAndDropsForeignLinks()
    {
        const string feed = """
            <rss><channel>
              <item><title>One</title><link>https://archlinux.org/news/one/</link><pubDate>Tue, 01 Dec 2026 10:00:00 +0000</pubDate></item>
              <item><title>Two</title><link>https://example.com/</link></item>
            </channel></rss>
            """;
        var news = Updates.ParseNews(feed);
        Assert.Equal(new News("One", "2026-12-01", "https://archlinux.org/news/one/"), news[0]);
        Assert.Equal("", news[1].Link);
    }

    [Fact]
    public void OnlyListedDesktopsAndNeverTheOneInUseCanBeChanged()
    {
        var known = Desktops.Parse("KDE Plasma\tyes\tyes\nXfce\tyes\tno\nMATE\tno\tno\n");
        Assert.Null(Desktops.Task("KDE Plasma", known));
        Assert.Null(Desktops.Task("; reboot", known));
        Assert.Equal(("remove", "xfce"), Desktops.Task("Xfce", known));
        Assert.Equal(("add", "mate"), Desktops.Task("MATE", known));
    }

    [Fact]
    public void ATaskRunsWhatItShowed()
    {
        var task = ScriptTask.RemoveApps(["vlc", "obs"])!;
        Assert.Equal(["arch-apps", "--remove", "vlc,obs", "--preview"], task.Preview);
        Assert.Equal(["apps-remove", "vlc,obs"], task.Request);
        Assert.Null(ScriptTask.RemoveApps([]));
        Assert.Equal(["desktop", "add", "mate"], ScriptTask.Desktop("MATE", Desktops.Parse("MATE\tno\tno\n"))!.Request);
    }

    [Fact]
    public void ReadsTheNeededPackages() =>
        Assert.Equal([new Needed("vlc", false), new Needed("brave-bin", true)],
            Apps.ParsePackages("repo vlc\naur brave-bin\nWarning: nothing\naur ;x\n"));

    [Fact]
    public void OnlyInstalledUnlockedAppsCanBeRemoved()
    {
        var known = Apps.Parse("vlc\tyes\tyes\tno\tno\tX\ngit\tyes\tyes\tno\tyes\tX\nobs\tno\tyes\tno\tno\tX\n");
        Assert.Equal(["vlc"], Apps.Removable(["vlc", "git", "obs", "linux"], known));
    }

    [Fact]
    public void OnlyListedMissingAppsCanBeInstalled()
    {
        var known = Apps.Parse("vlc\tyes\tyes\tno\tno\tX\nobs\tno\tyes\tyes\tno\tX\n");
        Assert.Equal(["obs"], Apps.Installable(["vlc", "obs", "; rm -rf /"], known));
    }
}

public class HelperTests
{
    [Fact]
    public void AnOlderOrMissingHelperIsNotRun()
    {
        var folder = Directory.CreateTempSubdirectory().FullName;
        File.WriteAllText(Path.Combine(folder, "old"), "exec sudo bash");
        File.WriteAllText(Path.Combine(folder, "new"), "--preview");
        Assert.False(Helpers.Previews("old", folder));
        Assert.False(Helpers.Previews("missing", folder));
        Assert.True(Helpers.Previews("new", folder));
    }
}
