using ArchUi.Packages;

public class PackageTests
{
    [Fact]
    public void JoinsRepositoryAndInstalledPackages()
    {
        var sync = PacmanText.Blocks("Repository : extra\nName : vlc\nVersion : 2\nInstalled Size : 1.00 KiB\n\nRepository : extra\nName : git\nVersion : 5\n");
        var local = PacmanText.Blocks("Name : vlc\nVersion : 1\nInstall Reason : Explicitly installed\n\nName : paru\nVersion : 3\n");
        var rows = Catalog.Build(sync, local, new HashSet<string>(), new HashSet<string> { "vlc" }, new Dictionary<string, AurPackage>());
        Assert.Equal(["git", "paru", "vlc"], rows.Select(r => r.Name));
        Assert.Null(rows[0].Installed);
        Assert.Equal("local", rows[1].Repo);
        Assert.Equal(new Entry("vlc", "1", "2", "extra", 1024, "", true, false, true), rows[2]);
    }

    [Fact]
    public void ReadsPackageInfoWithContinuedValues()
    {
        var fields = PacmanText.Info("Name            : vlc\nOptional Deps   : a: one\n                  b: two\n\nName : other\n");
        Assert.Equal([new Field("Name", "vlc"), new Field("Optional Deps", "a: one\nb: two")], fields);
    }

    [Fact]
    public void TakesTheMainCategoryOfAnApplication()
    {
        var found = new Dictionary<string, string>();
        Categories.Read(System.Xml.Linq.XDocument.Parse("""
            <components><component><pkgname>vlc</pkgname><categories><category>Player</category><category>AudioVideo</category></categories></component>
            <component><pkgname>font</pkgname></component></components>
            """), found);
        Assert.Equal(new Dictionary<string, string> { ["vlc"] = "AudioVideo" }, found);
    }

    [Theory]
    [InlineData("vlc", true)]
    [InlineData("gtk4+extra@2", true)]
    [InlineData("-Rdd", false)]
    [InlineData("a; reboot", false)]
    [InlineData("../etc", false)]
    public void AcceptsOnlyPackageNames(string name, bool valid) => Assert.Equal(valid, PacmanText.IsName(name));

    [Fact]
    public void TakesTheNameFromAPackageFile() =>
        Assert.Equal("lib32-foo-git", PacmanText.FromFile("/x/lib32-foo-git-1.2.r3-1-x86_64.pkg.tar.zst"));

    private static AurPackage Package(string name, params string[] depends) =>
        new(name, name, "1-1", null, null, null, 0, null, depends, null, null, null);

    [Fact]
    public async Task BuildsWhatIsNeededFirstAndSkipsWhatIsInstalled()
    {
        var aur = new[] { Package("app", "lib>=2", "gtk3", "bash"), Package("lib", "cmake") };
        var (order, repo) = await Planner.ResolveAsync(["app"],
            need => Task.FromResult(need == "bash"),
            name => Task.FromResult(name is "gtk3" or "cmake"),
            names => Task.FromResult(aur.Where(p => names.Contains(p.Name)).ToList()));
        Assert.Equal(["lib", "app"], order.Select(n => n.Package.Name));
        Assert.Equal([true, false], order.Select(n => n.AsDependency));
        Assert.Equal(["cmake", "gtk3"], repo);
    }

    [Fact]
    public async Task StopsWhenADependencyIsNowhere() =>
        await Assert.ThrowsAsync<InvalidOperationException>(() => Planner.ResolveAsync(["app"],
            _ => Task.FromResult(false), _ => Task.FromResult(false),
            names => Task.FromResult(names.Contains("app") ? [Package("app", "ghost")] : new List<AurPackage>())));
}
