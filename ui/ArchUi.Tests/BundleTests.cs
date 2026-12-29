using ArchUi;

public class BundleTests : IDisposable
{
    private readonly string root = Directory.CreateTempSubdirectory("bundles").FullName;
    private Bundles Store => new(Path.Combine(root, "config"), Path.Combine(root, "state"));

    public void Dispose() => Directory.Delete(root, true);

    [Fact]
    public void SavesAPlainListAndAddsToAnExistingName()
    {
        Assert.True(Store.Save("My streaming setup", [new("obs-studio", false), new("sunshine", true)]));
        Assert.True(Store.Save("My streaming setup", [new("vlc", false), new("obs-studio", false)]));
        var bundle = Assert.Single(Store.List());
        Assert.Equal([new BundlePackage("obs-studio", false), new("sunshine", true), new("vlc", false)], bundle.Packages);
        Assert.Contains("aur:sunshine", File.ReadAllLines(Path.Combine(root, "config", "My streaming setup.bundle")));
    }

    [Theory]
    [InlineData("../x")]
    [InlineData("a/b")]
    [InlineData(".hidden")]
    [InlineData("")]
    public void RefusesNamesThatAreNotFileNames(string name) => Assert.False(Store.Save(name, [new("vlc", false)]));

    [Fact]
    public void RecordsWhatItInstalledAndForgetsItWhenDeleted()
    {
        Store.Save("x", [new("vlc", false), new("git", false)]);
        Store.Record("x", ["vlc"]);
        Assert.Equal(["vlc"], Store.Find("x")!.Installed);
        Store.Delete("x");
        Store.Save("x", [new("vlc", false)]);
        Assert.Empty(Store.Find("x")!.Installed);
    }

    [Fact]
    public void KeepsWhatOthersUseOrRequire()
    {
        var requiredBy = new Dictionary<string, List<string>> { ["libfoo"] = ["app"], ["app"] = ["kept-thing"], ["solo"] = [] };
        // app stays for kept-thing, so libfoo stays for app; shared is another bundle's.
        Assert.Equal(["solo"], Bundles.Removable(["libfoo", "app", "solo", "shared"], new HashSet<string> { "shared" }, requiredBy));
    }

    [Fact]
    public void ReadsTheHelperContents()
    {
        var apps = Curated.ParseApps("dxvk\tvulkan-icd-loader vkd3d\tdxvk-bin\n");
        Assert.Equal([new BundlePackage("vulkan-icd-loader", false), new("vkd3d", false), new("dxvk-bin", true)], apps["dxvk"]);
        Assert.Equal(2, Curated.ParseDesktops("KDE Plasma\tplasma-desktop konsole \n")["KDE Plasma"].Count);
    }
}
