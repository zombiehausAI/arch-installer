using ArchUi.Packages;

namespace ArchUi.Tests;

public class AurDetailsTests
{
    private static AurPackage Package(string? maintainer, int votes, string url = "https://example.org") =>
        new("tool", "tool", "1-1", "A tool", url, maintainer, votes, null, null, null, null, null);

    [Fact]
    public void Warns_about_orphans_install_scripts_and_unchecked_downloads()
    {
        var info = AurDetails.SrcInfo("""
            pkgbase = tool
            	install = tool.install
            	source = local.patch
            	source = tool.tar.gz::https://example.org/v1.tar.gz
            	sha256sums = abc
            	sha256sums = SKIP
            """);
        var warnings = AurDetails.Warnings(Package(null, 2), info, DateTimeOffset.UtcNow);
        Assert.Equal(4, warnings.Count);
        Assert.Equal(["https://example.org/v1.tar.gz"], AurDetails.Downloads(info));
    }

    [Fact]
    public void A_version_control_checkout_needs_no_checksum()
    {
        var info = AurDetails.SrcInfo("\tsource = git+https://example.org/tool.git\n\tsha256sums = SKIP\n");
        Assert.Empty(AurDetails.Warnings(Package("someone", 50), info, DateTimeOffset.UtcNow));
    }

    [Fact]
    public void Says_when_the_recipe_is_missing() =>
        Assert.Single(AurDetails.Warnings(Package("someone", 50), null, DateTimeOffset.UtcNow));

    [Fact]
    public void Opens_only_web_addresses() =>
        Assert.Equal([AurDetails.Page("tool")], AurDetails.Links(Package("someone", 50, "file:///etc/passwd")));
}
