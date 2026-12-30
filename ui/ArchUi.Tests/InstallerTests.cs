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
            if (message.Contains("\"kind\":\"ended\"")) done.SetResult();
        }, ["bash", "-c", "printf '@@ask\\tyesno\\tconfirm\\tGo?\\t\\n'; read -r a; echo \"got $a\"; read -r b || echo closed"]);
        session.Start();
        await Task.Delay(500);
        Assert.True(session.Busy);
        session.Stop();
        await done.Task.WaitAsync(TimeSpan.FromSeconds(10));
        Assert.False(session.Busy);
        Assert.Contains(said, m => m.Contains("got y"));
    }
}
