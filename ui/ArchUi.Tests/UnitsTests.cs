using ArchUi;

namespace ArchUi.Tests;

public sealed class UnitsTests
{
    private static readonly List<TimerUnit> Timers =
        Units.Timers("system", "timer\tfstrim.timer\tactive\tenabled\tMon\t\tno\ntimer\tarch-timer-a.timer\tactive\tenabled\t\t\tyes\nnoise\n");

    private static readonly List<ServiceUnit> Services =
        Units.Services("user", "service\tpipewire.service\tactive\trunning\tenabled\tPipeWire\nservice\tshort\n");

    [Fact]
    public void ListsAreRead()
    {
        Assert.Equal(2, Timers.Count);
        Assert.False(Timers[0].Made);
        Assert.True(Timers[1].Made);
        Assert.Equal("PipeWire", Assert.Single(Services).Description);
    }

    [Theory]
    [InlineData(true, "stop", "user", "pipewire.service")]
    [InlineData(false, "stop", "system", "pipewire.service")]
    [InlineData(false, "mask", "user", "pipewire.service")]
    [InlineData(false, "stop", "user", "other.service")]
    public void OnlyListedServicesAreChanged(bool allowed, string action, string scope, string name) =>
        Assert.Equal(allowed, Units.ServiceRequest([action, scope, name], Services));

    [Theory]
    [InlineData(true, "run", "fstrim.timer")]
    [InlineData(false, "remove", "fstrim.timer")]
    [InlineData(true, "remove", "arch-timer-a.timer")]
    [InlineData(false, "run", "other.timer")]
    public void OnlyTimersMadeHereAreRemoved(bool allowed, string action, string name) =>
        Assert.Equal(allowed, Units.TimerRequest([action, "system", name], Timers));

    [Fact]
    public void ANewTimerIsHandedOnAsArchTimerTakesIt() =>
        Assert.Equal(["back-up", "calendar:daily", "yes", "ZGF0ZQ=="], Units.NewTimer(["user", "back-up", "calendar:daily", "yes"], "date")!);

    [Theory]
    [InlineData("root", "a", "calendar:daily", "no", "date")]
    [InlineData("user", "-a", "calendar:daily", "no", "date")]
    [InlineData("user", "../a", "calendar:daily", "no", "date")]
    [InlineData("user", "a", "daily", "no", "date")]
    [InlineData("user", "a", "calendar:daily\n[Service]", "no", "date")]
    [InlineData("user", "a", "boot:5", "maybe", "date")]
    [InlineData("user", "a", "boot:5", "no", "  ")]
    public void ABadTimerIsRefused(string scope, string name, string when, string persist, string command) =>
        Assert.Null(Units.NewTimer([scope, name, when, persist], command));
}
