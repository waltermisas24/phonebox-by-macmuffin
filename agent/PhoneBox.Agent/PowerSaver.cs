using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.Extensions.Logging;

namespace PhoneBox.Agent;

/// <summary>
/// Power saving while the panel is on the screen (display.powerSave): over adb, Wi-Fi, Bluetooth and location go off
/// and Do Not Disturb comes on; they go back the way they were when the panel leaves the screen, the setting is turned
/// off or the agent stops. What each phone had is written to disk before anything is changed, so a phone that is
/// unplugged in between gets it back the next time it connects. Screen brightness is the app's own job.
/// </summary>
internal sealed partial class PowerSaver(string path, ILogger log)
{
    /// <summary>Runs one "adb shell" command on the phone; throws when adb fails.</summary>
    internal delegate Task<string> Shell(string[] command, CancellationToken ct);

    /// <param name="Change">The command that saves power, or null when <paramref name="original"/> needs no change.</param>
    private sealed record Item(string Name, string[] Read, Func<string, string[]?> Change, Func<string, string[]> Undo);

    private static readonly Item[] Items =
    [
        new("wifi", ["settings", "get", "global", "wifi_on"],
            v => v == "0" ? null : ["svc", "wifi", "disable"], _ => ["svc", "wifi", "enable"]),
        new("bluetooth", ["settings", "get", "global", "bluetooth_on"],
            v => v == "0" ? null : ["svc", "bluetooth", "disable"], _ => ["svc", "bluetooth", "enable"]),
        new("location", ["settings", "get", "secure", "location_mode"],
            v => v == "0" ? null : ["settings", "put", "secure", "location_mode", "0"],
            v => ["settings", "put", "secure", "location_mode", v]),
        // a phone already in Do Not Disturb keeps the mode its owner chose
        new("dnd", ["settings", "get", "global", "zen_mode"],
            v => v == "0" ? ["cmd", "notification", "set_dnd", "priority"] : null, _ => ["cmd", "notification", "set_dnd", "off"]),
    ];

    /// <summary>Recorded for a setting that was looked at and left as it was: nothing to undo, and not asked again.</summary>
    private const string Untouched = "";

    private Dictionary<string, Dictionary<string, string>>? _state;
    private Dictionary<string, Dictionary<string, string>> State => _state ??= Load();

    /// <summary>The phones that still hold power-saving settings of ours.</summary>
    public IReadOnlyList<string> Active => [.. State.Keys];

    /// <summary>
    /// True when the panel is the focused window, false when another app is, null when Android does not say (the
    /// notification shade, the lock screen, a window change in progress): then nothing is changed either way.
    /// </summary>
    internal static bool? PanelInFront(string dumpsys)
    {
        var packages = Focus().Matches(dumpsys).Select(m => m.Groups[1].Value).ToList();
        if (packages.Count == 0) return null;
        return packages.Contains(UsbLink.Package);
    }

    [GeneratedRegex(@"mCurrentFocus=Window\{\S+ u\d+ ([\w.]+)/")]
    private static partial Regex Focus();

    /// <param name="wifi">False leaves Wi-Fi alone, and turns it back on if it was switched off here.</param>
    public async Task ApplyAsync(string device, bool wifi, Shell shell, CancellationToken ct)
    {
        foreach (var item in Items)
        {
            if (item.Name == "wifi" && !wifi)
            {
                await UndoAsync(device, item, shell, ct);
                continue;
            }
            if (State.TryGetValue(device, out var done) && done.ContainsKey(item.Name)) continue;
            var value = (await shell(item.Read, ct)).Trim();
            if (!int.TryParse(value, out _)) continue; // "null" or an error text: not a value that could be put back
            var change = item.Change(value);
            if (!State.TryGetValue(device, out var saved)) State[device] = saved = [];
            saved[item.Name] = change is null ? Untouched : value;
            if (!Save())
            {
                saved.Remove(item.Name); // never change what could not be written down
                continue;
            }
            if (change is null) continue;
            await shell(change, ct);
            log.LogInformation("{Device}: power saving: {Setting} reduced", device, item.Name);
        }
    }

    /// <summary>Puts back everything changed on the phone. What fails stays recorded and is tried again later.</summary>
    public async Task RestoreAsync(string device, Shell shell, CancellationToken ct)
    {
        foreach (var item in Items) await UndoAsync(device, item, shell, ct);
    }

    private async Task UndoAsync(string device, Item item, Shell shell, CancellationToken ct)
    {
        if (!State.TryGetValue(device, out var saved) || !saved.TryGetValue(item.Name, out var original)) return;
        if (original != Untouched)
        {
            try { await shell(item.Undo(original), ct); }
            catch (Exception ex) when (ex is IOException or TimeoutException)
            {
                log.LogWarning("{Device}: power saving: could not restore {Setting} ({Message})", device, item.Name, ex.Message);
                return;
            }
            log.LogInformation("{Device}: power saving: {Setting} restored", device, item.Name);
        }
        saved.Remove(item.Name);
        if (saved.Count == 0) State.Remove(device);
        Save();
    }

    private Dictionary<string, Dictionary<string, string>> Load()
    {
        if (!File.Exists(path)) return [];
        try { return JsonSerializer.Deserialize<Dictionary<string, Dictionary<string, string>>>(File.ReadAllText(path)) ?? []; }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException)
        {
            log.LogWarning("could not read powersave-originals.json ({Message})", ex.Message);
            return [];
        }
    }

    private bool Save()
    {
        try
        {
            AppPaths.WriteAllTextPrivate(path, JsonSerializer.Serialize(State));
            return true;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            log.LogWarning("could not save powersave-originals.json ({Message})", ex.Message);
            return false;
        }
    }
}
