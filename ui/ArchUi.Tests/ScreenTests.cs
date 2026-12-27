using ArchUi;

public class ScreenTests
{
    [Fact]
    public void PicksTheTerminalThatExistsAndKeepsValuesOutOfTheScript()
    {
        var (file, arguments) = Terminal.Find(f => f == "/usr/bin/kgx", Terminal.Install, "vlc,git")!.Value;
        Assert.Equal("/usr/bin/kgx", file);
        Assert.Equal(["--", "bash", "-c", Terminal.Install, "arch-ui", "vlc,git"], arguments);
    }

    [Fact]
    public void NoTerminalIsNull() => Assert.Null(Terminal.Find(_ => false, Terminal.Update));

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
        Assert.Null(Desktops.Script("KDE Plasma", known));
        Assert.Null(Desktops.Script("; reboot", known));
        Assert.Equal(Terminal.RemoveDesktop, Desktops.Script("Xfce", known));
        Assert.Equal(Terminal.AddDesktop, Desktops.Script("MATE", known));
    }

    [Fact]
    public void OnlyInstalledUnlockedAppsCanBeRemoved()
    {
        var known = Apps.Parse("vlc\tyes\tyes\tno\tno\ngit\tyes\tyes\tno\tyes\nobs\tno\tyes\tno\tno\n");
        Assert.Equal(["vlc"], Apps.Removable(["vlc", "git", "obs", "linux"], known));
    }

    [Fact]
    public void OnlyListedMissingAppsCanBeInstalled()
    {
        var known = Apps.Parse("vlc\tyes\tyes\tno\tno\nobs\tno\tyes\tyes\tno\n");
        Assert.Equal(["obs"], Apps.Installable(["vlc", "obs", "; rm -rf /"], known));
    }
}
