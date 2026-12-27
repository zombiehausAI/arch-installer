using ArchUi;

public class PendingTests
{
    [Fact]
    public void ReadsTheLinesWithoutTheAdvice()
    {
        var file = Path.GetTempFileName();
        File.WriteAllText(file, "12 package update(s): run arch-update\nNewer helper commands: run arch-tools update\n");
        Assert.Equal(["12 package update(s)", "Newer helper commands"], Pending.Read(file));
        File.Delete(file);
    }

    [Fact]
    public void NoFileMeansNothingWaiting() => Assert.Empty(Pending.Read("/nonexistent/arch-updates/pending"));
}
