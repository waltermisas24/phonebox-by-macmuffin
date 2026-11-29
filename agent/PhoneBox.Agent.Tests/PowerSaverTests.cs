using Microsoft.Extensions.Logging.Abstractions;
using PhoneBox.Agent;
using Xunit;

/// <summary>PowerSaver against a pretend phone: a dictionary of settings and the commands that change them.</summary>
public sealed class PowerSaverTests : IDisposable
{
    private readonly string _dir = Path.Combine(Path.GetTempPath(), "phonebox-power-" + Guid.NewGuid().ToString("N"));
    public PowerSaverTests() => Directory.CreateDirectory(_dir);
    public void Dispose() { try { Directory.Delete(_dir, true); } catch { } }

    private string File_ => Path.Combine(_dir, "powersave-originals.json");
    private PowerSaver New() => new(File_, NullLogger.Instance);

    private readonly Dictionary<string, string> _phone = new()
    {
        ["wifi_on"] = "1", ["bluetooth_on"] = "1", ["location_mode"] = "3", ["zen_mode"] = "0",
    };
    private bool _unplugged;

    private Task<string> Shell(string[] c, CancellationToken ct)
    {
        if (_unplugged) throw new IOException("device not found");
        switch (string.Join(' ', c))
        {
            case "svc wifi disable": _phone["wifi_on"] = "0"; break;
            case "svc wifi enable": _phone["wifi_on"] = "1"; break;
            case "svc bluetooth disable": _phone["bluetooth_on"] = "0"; break;
            case "svc bluetooth enable": _phone["bluetooth_on"] = "1"; break;
            case "cmd notification set_dnd priority": _phone["zen_mode"] = "1"; break;
            case "cmd notification set_dnd off": _phone["zen_mode"] = "0"; break;
            default:
                if (c[1] == "get") return Task.FromResult(_phone[c[3]] + "\n");
                _phone[c[3]] = c[4];
                break;
        }
        return Task.FromResult("");
    }

    private string Snapshot() => string.Join(",", _phone.OrderBy(p => p.Key).Select(p => p.Key + "=" + p.Value));

    [Fact]
    public async Task Saves_then_puts_everything_back()
    {
        var before = Snapshot();
        var saver = New();
        await saver.ApplyAsync("A", true, Shell, default);
        Assert.Equal("bluetooth_on=0,location_mode=0,wifi_on=0,zen_mode=1", Snapshot());
        await saver.RestoreAsync("A", Shell, default);
        Assert.Equal(before, Snapshot());
        Assert.Empty(saver.Active);
    }

    [Fact]
    public async Task Leaves_alone_what_was_already_off_or_chosen_by_the_owner()
    {
        _phone["bluetooth_on"] = "0";
        _phone["zen_mode"] = "2";
        var before = Snapshot();
        var saver = New();
        await saver.ApplyAsync("A", true, Shell, default);
        await saver.RestoreAsync("A", Shell, default);
        Assert.Equal(before, Snapshot());
    }

    [Fact]
    public async Task A_second_round_does_not_record_the_saving_values_as_originals()
    {
        var before = Snapshot();
        var saver = New();
        await saver.ApplyAsync("A", true, Shell, default);
        await saver.ApplyAsync("A", true, Shell, default);
        await saver.RestoreAsync("A", Shell, default);
        Assert.Equal(before, Snapshot());
    }

    [Fact]
    public async Task An_unplugged_phone_is_restored_later_even_by_a_new_agent()
    {
        var before = Snapshot();
        await New().ApplyAsync("A", true, Shell, default);
        _unplugged = true;
        var saver = New();
        await saver.RestoreAsync("A", Shell, default);
        Assert.Equal(["A"], saver.Active);
        _unplugged = false;
        await New().RestoreAsync("A", Shell, default);
        Assert.Equal(before, Snapshot());
        Assert.Empty(New().Active);
    }

    [Fact]
    public async Task Wifi_stays_on_when_not_wanted_and_comes_back_when_the_choice_changes()
    {
        var saver = New();
        await saver.ApplyAsync("A", false, Shell, default);
        Assert.Equal("1", _phone["wifi_on"]);
        await saver.ApplyAsync("A", true, Shell, default);
        Assert.Equal("0", _phone["wifi_on"]);
        await saver.ApplyAsync("A", false, Shell, default);
        Assert.Equal("1", _phone["wifi_on"]);
    }

    [Theory]
    [InlineData("  mCurrentFocus=Window{2c54d6e u0 net.oxog.phonebox.deskpanel/net.oxog.phonebox.deskpanel.MainActivity}", true)]
    [InlineData("  mCurrentFocus=Window{e711722 u0 com.tblenovo.launcher/com.android.searchlauncher.SearchLauncher}", false)]
    [InlineData("  mCurrentFocus=Window{786091f u0 NotificationShade}", null)]
    [InlineData("  mCurrentFocus=null", null)]
    [InlineData("", null)]
    public void Reads_which_app_is_in_front(string dumpsys, bool? expected) =>
        Assert.Equal(expected, PowerSaver.PanelInFront(dumpsys));
}
