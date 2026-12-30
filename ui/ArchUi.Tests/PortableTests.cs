using ArchUi;

public class PortableTests
{
    private static readonly List<Drive> Drives = Portable.Parse(
        "Looking...\ndrive\t/dev/sda\t80G\tSSD\tABC1234\tok\tyes\tyes\ndrive\t/dev/nvme1n1\t1T\tX\tY\tit is not a USB drive\tno\tno\n");

    private static readonly string[] Build = ["mode=build", "disk=/dev/sda", "portable_serial=1234", "username=me", "backup=no"];

    [Fact]
    public void ReadsDrives() => Assert.Equal(new Drive("/dev/sda", "80G", "SSD", "ABC1234", "ok", true, true), Drives[0]);

    [Fact]
    public void MakesTheHelpersLines()
    {
        var (lines, error) = Portable.Request(Build, "$6$salt$hash", Drives);
        Assert.Null(error);
        Assert.Contains("disk=/dev/sda\n", lines);
        Assert.EndsWith("password_hash=$6$salt$hash\n", lines);
    }

    [Theory]
    [InlineData("disk=/dev/nvme1n1")]
    [InlineData("portable_serial=9999")]
    [InlineData("confirm=yes")]
    [InlineData("hostname=a\nbackup=no")]
    public void RefusesWhatItShould(string wrong)
    {
        var answers = Build.Where(a => a.Split('=')[0] != wrong.Split('=')[0]).Append(wrong).ToArray();
        Assert.NotNull(Portable.Request(answers, "$6$salt$hash", Drives).Error);
    }

    [Fact]
    public void ALinuxOnTheDriveNeedsAnAnswerAboutABackup() =>
        Assert.NotNull(Portable.Request(Build[..4], "$6$salt$hash", Drives).Error);
}

public sealed class PortableBundleTests
{
    private static readonly Drive[] Listed = [new("/dev/sda", "80G", "SSD", "ABC1234", "ok", false, false)];
    private static readonly string[] Answers = ["mode=build", "disk=/dev/sda", "portable_serial=1234", "username=me", "bundle=mine", "bundle_aur=yes"];

    [Fact]
    public void TheBundleGoesAsNamesNotAsAFile()
    {
        var (lines, _) = Portable.Request(Answers, "$6$x", Listed, _ => new Bundle("mine", [new("vlc", false), new("yay", true)], []));
        Assert.Contains("bundle_packages=vlc,aur:yay\n", lines);
        Assert.DoesNotContain("bundle=", lines);
    }

    [Fact]
    public void AMissingBundleStopsTheDrive() => Assert.Null(Portable.Request(Answers, "$6$x", Listed, _ => null).Lines);
}
