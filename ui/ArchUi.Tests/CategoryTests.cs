using ArchUi.Packages;

namespace ArchUi.Tests;

public class CategoryTests
{
    private static readonly Dictionary<string, string> Official = new() { ["gimp"] = "Graphics" };

    [Theory]
    [InlineData("gimp-git", "game", "Graphics")]
    [InlineData("thing", "Game", "Game")]
    [InlineData("thing", "music player chat", "AudioVideo")]
    [InlineData("thing", "rust", "")]
    public void An_aur_package_gets_its_category(string name, string keywords, string expected) =>
        Assert.Equal(expected, Categories.ForAur(name, keywords.Split(' '), Official));
}
