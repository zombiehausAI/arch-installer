using ArchUi;

public class DoctorReportTests
{
    private const string Output = """

        Boot
          [ ok ] booted in UEFI mode
          [ -- ] Secure Boot is off in the firmware

        Services
          [FAIL] failed units:
                 foo.service loaded failed failed Foo

        1 check(s) failed.
        """;

    [Fact]
    public void ReadsSectionsAndStatuses()
    {
        var sections = DoctorReport.Parse(Output);
        Assert.Equal(["Boot", "Services"], sections.Select(s => s.Name));
        Assert.Equal(["ok", "note"], sections[0].Checks.Select(c => c.Status));
    }

    [Fact]
    public void KeepsDetailLinesWithTheirCheck()
    {
        var check = Assert.Single(DoctorReport.Parse(Output)[1].Checks);
        Assert.Equal("failed units:\nfoo.service loaded failed failed Foo", check.Text);
    }

    [Theory]
    [InlineData("")]
    [InlineData("All checks passed.")]
    public void NoChecksMeansNoSections(string output) => Assert.Empty(DoctorReport.Parse(output));
}
