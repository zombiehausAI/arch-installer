using ArchUi.Packages;

namespace ArchUi.Tests;

public class KeyTests
{
    [Fact]
    public void Takes_only_fingerprints_from_the_recipe() =>
        Assert.Equal(["7C20ADCD35D9797789B6BCC046D62DD9F1DE636E"],
            Keys.Wanted("\tvalidpgpkeys = 7C20ADCD35D9797789B6BCC046D62DD9F1DE636E\n\tvalidpgpkeys = --evil\n"));

    [Fact]
    public void Asks_the_key_server_when_the_recipe_brings_no_key() =>
        Assert.Equal("--recv-keys", Keys.Command("/nonexistent", "0123456789ABCDEF")[1]);
}
