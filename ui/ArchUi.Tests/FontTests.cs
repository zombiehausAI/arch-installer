using ArchUi;

public class FontTests
{
    [Theory]
    [InlineData("'Noto Sans,  10'", "Noto Sans", 10)]
    [InlineData("Cantarell 11", "Cantarell", 11)]
    [InlineData("Ubuntu Sans Semi-Bold 10.5", "Ubuntu Sans", 10.5)]
    public void ReadsGtkNames(string text, string family, double size) => Assert.Equal(new Font(family, size), Fonts.ParseGtk(text));

    [Theory]
    [InlineData("")]
    [InlineData("Noto Sans")]
    [InlineData("Noto Sans 400")]
    public void RefusesWhatIsNotOne(string text) => Assert.Null(Fonts.ParseGtk(text));

    [Fact]
    public void ReadsKdesGeneralFont() => Assert.Equal(new Font("Inter", 11),
        Fonts.ParseKde(["[Other]", "font=Wrong,9,-1", "[General]", "font=Inter,11,-1,5,400,0"]));
}
