using ArchUi;

namespace ArchUi.Tests;

public sealed class ImportTests
{
    [Fact]
    public void NamesAreReadOutOfWhatPeoplePaste()
    {
        var (listed, skipped) = Import.Read("# mine\nvlc   # player\r\n- mpv\naur:paru-bin\nfirefox 128.0-1\nsudo pacman -S x\n$(id)\n\nvlc\n");
        Assert.Equal([("vlc", false), ("mpv", false), ("paru-bin", true), ("firefox", false)], listed);
        Assert.Equal(["sudo pacman -S x", "$(id)"], skipped);
    }

    [Fact]
    public void EachNameIsFoundInTheRepositoriesOrTheAur()
    {
        var (found, unknown) = Import.Resolve([("vlc", false), ("yay", false), ("git", true), ("nope", false)],
            new HashSet<string> { "vlc", "git" }, new HashSet<string> { "yay" });
        Assert.Equal([new("vlc", false), new("yay", true), new("git", false)], found);
        Assert.Equal(["nope"], unknown);
    }

    [Theory]
    [InlineData("https://gist.github.com/me/0123abcdef", "gist", "https://api.github.com/gists/0123abcdef")]
    [InlineData("https://github.com/me/dots/blob/main/pkg/list.txt", "file", "https://raw.githubusercontent.com/me/dots/main/pkg/list.txt")]
    [InlineData("https://gitlab.com/me/dots/-/blob/main/list.txt", "file", "https://gitlab.com/me/dots/-/raw/main/list.txt")]
    [InlineData("https://example.org/list", "file", "https://example.org/list")]
    public void LinksLeadToTheList(string address, string kind, string url) =>
        Assert.Equal(new Link(kind, url), Import.For(address));

    [Theory]
    [InlineData("http://example.org/list")]
    [InlineData("file:///etc/passwd")]
    [InlineData("https://me:secret@example.org/list")]
    [InlineData("vlc")]
    public void OnlyPlainHttpsAddressesAreFetched(string address) => Assert.Null(Import.For(address));

    [Fact]
    public void ARepositoryOffersItsPackageLists()
    {
        var link = Import.For("https://github.com/me/dots/tree/main/arch")!;
        var files = Import.RepoFiles("""
            {"tree":[{"type":"blob","path":"arch/pkglist.txt"},{"type":"blob","path":"arch/PKGBUILD"},
            {"type":"blob","path":"arch/a b.bundle"},{"type":"blob","path":"packages.txt"},{"type":"tree","path":"arch/pkgs"}]}
            """, link);
        Assert.Equal(["arch/pkglist.txt", "arch/a b.bundle"], files.Select(f => f.Name));
        Assert.Equal("https://raw.githubusercontent.com/me/dots/main/arch/a%20b.bundle", files[1].Url);
    }

    [Fact]
    public void ABundleKeepsWhereItCameFrom()
    {
        var folder = Directory.CreateTempSubdirectory().FullName;
        try
        {
            var bundles = new Bundles(folder, Path.Combine(folder, "state"));
            Assert.True(bundles.Save("x", [new("vlc", false)], "https://example.org/list"));
            Assert.True(bundles.Save("x", [new("mpv", false)]));
            Assert.Equal("https://example.org/list", bundles.Find("x")!.Source);
            Assert.True(bundles.Replace("x", [new("git", false)]));
            Assert.Equal("git", Assert.Single(bundles.Find("x")!.Packages).Name);
            Assert.Equal("https://example.org/list", bundles.Find("x")!.Source);
        }
        finally
        {
            Directory.Delete(folder, true);
        }
    }
}
