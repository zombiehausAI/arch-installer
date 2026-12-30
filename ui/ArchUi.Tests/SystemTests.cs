using ArchUi;

public class SystemTests
{
    [Fact]
    public void ReadsTheFirewall()
    {
        var state = SystemData.Firewall("Rule added\nstate\ton\nrule\tallow 22/tcp\t22\ttcp\tany\tallow\nservice\tssh\ton\tany\n");
        Assert.Equal("on", state.State);
        Assert.Equal(new FirewallRule("allow 22/tcp", "22", "tcp", "any", "allow"), Assert.Single(state.Rules));
        Assert.Equal(new FirewallService("ssh", true, "any"), Assert.Single(state.Services));
        Assert.Equal("firewalld", SystemData.Firewall("state\tother\tfirewalld\n").Other);
    }

    [Fact]
    public void ReadsDevicesAndRules()
    {
        var state = SystemData.Devices("device\t231d:0224\tVKB stick\ndevice\t0489:e10a\t\nrule\t50-vkb.rules\t\n");
        Assert.Equal(2, state.Devices.Count);
        Assert.Equal(new DeviceRule("50-vkb.rules", ""), Assert.Single(state.Rules));
    }

    [Fact]
    public void ReadsSettingsAndCountries()
    {
        var (values, servers) = SystemData.Settings("mirrors.count\t20\nmirrors.server\thttps://a/\nmirrors.server\thttps://b/\n");
        Assert.Equal("20", values["mirrors.count"]);
        Assert.Equal(2, servers.Count);
        Assert.Equal([new Country("AL", "Albania"), new Country("DE", "Germany")],
            SystemData.Countries(["# comment", "DE\tGermany", "AL\tAlbania"]));
    }
}
