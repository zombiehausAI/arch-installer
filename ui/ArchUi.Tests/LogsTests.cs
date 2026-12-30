using ArchUi;

public class LogsTests
{
    [Fact]
    public void CleansColourAndProgressLines()
    {
        Assert.Equal("done 100%\nred", Logs.Clean("\u001b[1mget 1%\rdone 100%\u001b[0m\r\n\u001b[31mred\u001b(B\n"));
        Assert.Equal(Logs.Kept, Logs.Clean(string.Concat(Enumerable.Repeat("x\n", Logs.Kept + 5))).Split('\n').Length);
    }

    [Fact]
    public void OffersOnlyItsOwnLogs()
    {
        Assert.True(Logs.Known("portable"));
        Assert.True(Logs.Known("system"));
        Assert.False(Logs.Known("/etc/shadow"));
    }
}
