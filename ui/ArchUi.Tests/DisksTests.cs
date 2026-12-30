using ArchUi;

public class DisksTests
{
    private const string Shown =
        "fs\tu1\t\t/home\thome\t1000\t400\t600\traid1\tno\n" +
        "dev\tu1\t1\t/dev/sda\t1000\t500\tAAAA1111\tDisk A\t0\n" +
        "dev\tu1\t2\tmissing\t1000\t500\t\t\t0\n" +
        "scrub\tu1\tfinished\tMon Dec 28\tno errors found\n" +
        "progress\tu1\t3 out of 10 chunks balanced\n" +
        "sub\tu1\t@home\t/home\n" +
        "sub\tu1\t@games\t\n" +
        "snapshots\tu1\t12\n" +
        "drive\t/dev/sda\t1T\tAAAA1111\tDisk A\n" +
        "part\t/dev/sda\t/dev/sda1\t1T\tbtrfs\t\n" +
        "mount\t/dev/sda1\t/home\t@home\n" +
        "disk\t/dev/sdc\t2T\tCCCC3333\tDisk C\tused\text4 \"old\"\n" +
        "disk\t/dev/sdd\t1T\tDDDD4444\tDisk D\trefused\t/dev/sdd1 is in use\n" +
        "task\trunning\tAdd /dev/sdc to /home\n";

    [Fact]
    public void ReadsFilesystemsDisksAndTheTask()
    {
        var state = Disks.Parse("WARNING: noise\n" + Shown);
        var home = Assert.Single(state.Filesystems);
        Assert.Equal(("/home", "home", 400L, "raid1", false), (home.Mount, home.Role, home.Used, home.Profile, home.Missing));
        Assert.Equal(-1, home.Members[1].Errors);
        Assert.Equal("Last checked Mon Dec 28: no errors found.", home.Scrub);
        Assert.Equal("3 out of 10 chunks balanced", home.Progress);
        Assert.Equal(["used", "refused"], state.Disks.Select(d => d.State));
        Assert.Equal(new DiskTask("running", "Add /dev/sdc to /home"), state.Task);
        Assert.Equal("Never checked.", Disks.Parse("fs\tu\t\t/\tsystem\t1\t1\t1\tsingle\tno\nscrub\tu\tnever\n").Filesystems[0].Scrub);
    }

    [Fact]
    public void ReadsWhatIsOnEachDiskAndTheSubvolumes()
    {
        var state = Disks.Parse(Shown);
        var home = state.Filesystems[0];
        Assert.Equal([new Subvolume("@home", "/home"), new Subvolume("@games", "")], home.Subvolumes);
        Assert.Equal(12, home.Snapshots);
        var part = Assert.Single(Assert.Single(state.Drives).Parts);
        Assert.Equal(("/dev/sda1", "btrfs"), (part.Device, part.Type));
        Assert.Equal(new DiskMount("/home", "@home"), Assert.Single(part.Mounts));
    }

    [Fact]
    public void AsksOnlyAboutWhatWasListed()
    {
        var state = Disks.Parse(Shown);
        Assert.True(Disks.Known(state, ["add", "/dev/sdc", "/home", "mirror"]));
        Assert.True(Disks.Known(state, ["remove", "/dev/sda", "/home"]));
        Assert.True(Disks.Known(state, ["replace", "2", "/dev/sdc", "/home"]));
        Assert.True(Disks.Known(state, ["mirror", "/home", "off"]));
        Assert.True(Disks.Known(state, ["storage", "/dev/sdc", "games"]));
        Assert.False(Disks.Known(state, ["add", "/dev/sdd", "/home"]));
        Assert.False(Disks.Known(state, ["add", "/dev/sdc", "/var"]));
        Assert.False(Disks.Known(state, ["remove", "/dev/sdc", "/home"]));
        Assert.False(Disks.Known(state, ["storage", "/dev/sdc", "../etc"]));
        Assert.False(Disks.Known(state, ["add", "/dev/sdc", "/home", "--confirm"]));
        Assert.False(Disks.Known(state, ["scrub", "/home", "start"]));
    }

    [Fact]
    public void ReadsAPlan()
    {
        var plan = Disks.Plan("plan\twhat\tAdd it\nplan\tdisk\t/dev/sdc\nplan\tcode\tthe last 4\nplan\tstep\twipefs -aq /dev/sdc\n");
        Assert.NotNull(plan);
        Assert.Equal(("Add it", "/dev/sdc", "wipefs -aq /dev/sdc"), (plan.What, plan.Device, Assert.Single(plan.Steps)));
        Assert.Null(Disks.Plan("ERROR: no\n"));
    }
}
