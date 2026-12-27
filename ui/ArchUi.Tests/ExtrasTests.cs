using ArchUi.Packages;

namespace ArchUi.Tests;

public class ExtrasTests
{
    [Fact]
    public void Reads_optional_dependency_lines() =>
        Assert.Equal([("cups", "printing"), ("pipewire", ""), ("qt6", "")],
            Extras.Parse(["cups>=2: printing [installed]", "pipewire [installed]", "qt6", "None"]));

    [Fact]
    public void An_optional_dependency_that_is_required_stays() =>
        Assert.False(Extras.CanGo(new Dictionary<string, string> { ["Required By"] = "other" }, new HashSet<string> { "app" }).Free);

    [Fact]
    public void Says_who_else_likes_to_have_it()
    {
        var info = new Dictionary<string, string> { ["Required By"] = "app", ["Optional For"] = "app  viewer" };
        Assert.Equal((true, "also optional for viewer"), Extras.CanGo(info, new HashSet<string> { "app" }));
    }
}
