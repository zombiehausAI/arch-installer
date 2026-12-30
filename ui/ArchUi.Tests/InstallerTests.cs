using ArchUi.Installer;

namespace ArchUi.Tests;

public sealed class InstallerTests
{
    private static Question Ask(params string[] fields) => Question.Read($"@@ask\t{string.Join('\t', fields)}")!;

    [Fact]
    public void QuestionsAreRead()
    {
        var disk = Ask("choose", "disk", "Disk", "/dev/sda  80G", "/dev/sdb  1T");
        Assert.Equal(2, disk.Choices.Count);
        Assert.Equal("archbox", Ask("text", "hostname", "Hostname", "archbox").Default);
        var apps = Ask("multi", "apps", "Applications", "vlc", "vlc|Media", "git|Tools");
        Assert.Equal(("vlc", new Choice("git", "Tools")), (apps.Default, apps.Choices[1]));
        Assert.Null(Question.Read("Looking for existing home folders..."));
        Assert.Null(Question.Read("@@ask\tother\tx\ty"));
    }

    [Theory]
    [InlineData("choose", "1", true)]
    [InlineData("choose", "3", false)]
    [InlineData("choose", "0", false)]
    [InlineData("yesno", "y", true)]
    [InlineData("yesno", "yes please", false)]
    [InlineData("text", "a\nb", false)]
    [InlineData("password", "", false)]
    [InlineData("approve", "y", true)]
    [InlineData("approve", "1", false)]
    [InlineData("multi", "one,two", true)]
    [InlineData("multi", "none", true)]
    [InlineData("multi", "one,evil", false)]
    public void OnlyFittingAnswersAreSent(string type, string value, bool fits)
    {
        var question = type == "multi" ? Ask(type, "k", "p", "", "one|a", "two|a") : Ask(type, "k", "p", "one", "two");
        Assert.Equal(fits, question.Answer(value) is not null);
    }

    [Fact]
    public void ColorsAreTakenOff() => Assert.Equal("==> done", Question.Plain("\u001b[1m\u001b[32m==>\u001b[0m done\r"));

    // A stand-in installer: the answers arrive on its standard input, one a line.
    [Fact]
    public async Task AnswersReachTheInstaller()
    {
        var said = new List<string>();
        var done = new TaskCompletionSource();
        Session session = null!;
        session = new Session(message =>
        {
            lock (said) said.Add(message);
            if (message.Contains("\"kind\":\"question\""))
            {
                session.Answer("wrong-key", "y");
                session.Answer("confirm", "y");
            }
            // There is no Back once the plan is approved.
            if (message.Contains("\"kind\":\"answered\"")) session.Back();
            if (message.Contains("\"kind\":\"ended\"")) done.SetResult();
        }, ["bash", "-c", "printf '@@ask\\tapprove\\tconfirm\\tGo?\\tplan\\n'; read -r a; echo \"got $a\"; read -r b || echo closed"]);
        session.Start();
        await Task.Delay(500);
        Assert.True(session.Busy);
        session.Stop();
        await done.Task.WaitAsync(TimeSpan.FromSeconds(10));
        Assert.False(session.Busy);
        Assert.Contains(said, m => m.Contains("got y"));
    }

    // A stand-in installer that starts over on Back, as ask_rounds does. The disks change their
    // order in the second run.
    [Fact]
    public async Task BackAsksAgain()
    {
        const string script = """
            ask() { local IFS=$'\t'; printf '@@ask\t%s\n' "$*"; read -r reply; echo "$2=$reply"; [[ $reply != $'\x18' ]]; }
            disks=(sda sdb)
            while :; do
                ask choose disk Disk "${disks[@]}" && ask text host Name box && ask text zone Zone UTC && break
                disks=(sdb sda)
            done
            """;
        var said = new List<string>();
        var done = new TaskCompletionSource();
        var asked = 0;
        Session session = null!;
        session = new Session(message =>
        {
            lock (said) said.Add(message);
            if (message.Contains("\"kind\":\"ended\"")) done.TrySetResult();
            if (!message.Contains("\"kind\":\"question\"")) return;
            switch (++asked)
            {
                case 1: session.Answer("disk", "2"); break;
                case 2: session.Answer("host", "one"); break;
                case 3: session.Back(); break;
                case 4: session.Answer("host", "two"); break;
                case 5: session.Back(1); break;
                case 6: session.Answer("host", "three"); break;
                case 7: session.Answer("zone", "UTC"); break;
            }
        }, ["bash", "-c", script]);
        session.Start();
        await done.Task.WaitAsync(TimeSpan.FromSeconds(10));
        // The disk picked was sdb, now the first one; the page starts the name with the old one.
        Assert.Contains(said, m => m.Contains("\"line\":\"disk=1\""));
        Assert.Contains(said, m => m.Contains("\"line\":\"host=three\""));
        Assert.Contains(said, m => m.Contains("\"previous\":\"one\""));
        Assert.Contains(said, m => m.Contains("\"at\":1,\"key\":\"host\",\"prompt\":\"Name\",\"answer\":\"two\""));
        Assert.Equal(7, asked);
    }
}
