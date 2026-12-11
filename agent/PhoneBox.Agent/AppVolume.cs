using System.Diagnostics;
using System.Runtime.InteropServices;

namespace PhoneBox.Agent;

/// <summary>What the panel shows for the volume of the program that is playing the song (apart from the PC's master volume).</summary>
public sealed record AppAudioSnapshot(string Name, int Volume, bool Muted);

/// <summary>
/// The volume of one program's audio, as Windows' volume mixer has it (Core Audio sessions), so the program that plays
/// the song can be turned down without touching the master volume. The program is found from the media session's
/// app id ("OperaSoftware.OperaGXWebBrowser..." -> the sessions of every opera.exe).
/// </summary>
public static class AppVolume
{
    private static readonly Lock Gate = new();
    private static string? _cachedFor;
    private static long _cachedAt;
    private static AppAudioSnapshot? _cached;

    public static AppAudioSnapshot? Read(string? sourceId)
    {
        if (string.IsNullOrWhiteSpace(sourceId)) return null;
        lock (Gate)
        {
            if (_cachedFor == sourceId && Environment.TickCount64 - _cachedAt < 700) return _cached;
            AppAudioSnapshot? result = null;
            try
            {
                var found = Matching(sourceId);
                if (found.Count > 0)
                {
                    var best = found.OrderByDescending(f => f.Active).ThenByDescending(f => f.Volume).First();
                    result = new AppAudioSnapshot(MediaAppName.Friendly(sourceId), best.Volume, found.All(f => f.Muted));
                }
            }
            catch { /* no audio service: the row stays off */ }
            (_cachedFor, _cachedAt, _cached) = (sourceId, Environment.TickCount64, result);
            return result;
        }
    }

    /// <summary>Sets the level (0-100) of every session of the program, or flips its mute when <paramref name="level"/> is null.</summary>
    public static bool Set(string? sourceId, int? level, bool toggleMute)
    {
        if (string.IsNullOrWhiteSpace(sourceId)) return false;
        lock (Gate)
        {
            try
            {
                var found = Matching(sourceId);
                if (found.Count == 0) return false;
                var mute = !found.All(f => f.Muted);
                var ctx = Guid.Empty;
                foreach (var f in found)
                {
                    if (toggleMute) f.Simple.SetMute(mute, ref ctx);
                    else if (level is { } l)
                    {
                        f.Simple.SetMasterVolume(Math.Clamp(l, 0, 100) / 100f, ref ctx);
                        if (l > 0) f.Simple.SetMute(false, ref ctx);
                    }
                }
                _cachedFor = null; // the next reading is a fresh one
                return true;
            }
            catch { return false; }
        }
    }

    private sealed record Found(ISimpleAudioVolume Simple, int Volume, bool Muted, bool Active);

    private static List<Found> Matching(string sourceId)
    {
        var id = sourceId.ToLowerInvariant();
        var list = new List<Found>();
        // by CLSID, not a second ComImport class: AudioControl already declares one with the same id, and the runtime mixes the two up
        var en = (IMMDeviceEnumerator)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("BCDE0395-E52F-467C-8E3D-C4579291692E"))!)!;
        Marshal.ThrowExceptionForHR(en.GetDefaultAudioEndpoint(0, 1, out var dev));
        var iid = typeof(IAudioSessionManager2).GUID;
        Marshal.ThrowExceptionForHR(dev.Activate(ref iid, 23, IntPtr.Zero, out var obj));
        var mgr = (IAudioSessionManager2)obj;
        Marshal.ThrowExceptionForHR(mgr.GetSessionEnumerator(out var sessions));
        sessions.GetCount(out var count);
        var names = new Dictionary<uint, string?>();
        for (var i = 0; i < count; i++)
        {
            if (sessions.GetSession(i, out var ctl) != 0) continue;
            ctl.GetProcessId(out var pid);
            if (pid == 0) continue; // the system sounds
            if (!names.TryGetValue(pid, out var name))
            {
                try { name = Process.GetProcessById((int)pid).ProcessName.ToLowerInvariant(); } catch { name = null; }
                names[pid] = name;
            }
            if (name is not { Length: >= 3 } || !id.Contains(name)) continue;
            var simple = (ISimpleAudioVolume)ctl;
            simple.GetMasterVolume(out var v);
            simple.GetMute(out var m);
            ctl.GetState(out var state);
            list.Add(new Found(simple, (int)Math.Round(v * 100), m, state == 1));
        }
        return list;
    }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDeviceEnumerator
    {
        [PreserveSig] int EnumAudioEndpoints(int dataFlow, int stateMask, out IntPtr devices);
        [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice endpoint);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDevice
    {
        [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object iface);
    }

    [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IAudioSessionManager2
    {
        [PreserveSig] int GetAudioSessionControl(IntPtr groupingParam, uint flags, out IntPtr control);
        [PreserveSig] int GetSimpleAudioVolume(IntPtr groupingParam, uint flags, out IntPtr volume);
        [PreserveSig] int GetSessionEnumerator(out IAudioSessionEnumerator sessions);
        [PreserveSig] int RegisterSessionNotification(IntPtr notify);
        [PreserveSig] int UnregisterSessionNotification(IntPtr notify);
        [PreserveSig] int RegisterDuckNotification([MarshalAs(UnmanagedType.LPWStr)] string sessionId, IntPtr notify);
        [PreserveSig] int UnregisterDuckNotification(IntPtr notify);
    }

    [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IAudioSessionEnumerator
    {
        [PreserveSig] int GetCount(out int count);
        [PreserveSig] int GetSession(int index, out IAudioSessionControl2 session);
    }

    [ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IAudioSessionControl2
    {
        // IAudioSessionControl
        [PreserveSig] int GetState(out int state);
        [PreserveSig] int GetDisplayName(out IntPtr name);
        [PreserveSig] int SetDisplayName([MarshalAs(UnmanagedType.LPWStr)] string value, ref Guid ctx);
        [PreserveSig] int GetIconPath(out IntPtr path);
        [PreserveSig] int SetIconPath([MarshalAs(UnmanagedType.LPWStr)] string value, ref Guid ctx);
        [PreserveSig] int GetGroupingParam(out Guid param);
        [PreserveSig] int SetGroupingParam(ref Guid param, ref Guid ctx);
        [PreserveSig] int RegisterAudioSessionNotification(IntPtr notify);
        [PreserveSig] int UnregisterAudioSessionNotification(IntPtr notify);
        // IAudioSessionControl2
        [PreserveSig] int GetSessionIdentifier(out IntPtr id);
        [PreserveSig] int GetSessionInstanceIdentifier(out IntPtr id);
        [PreserveSig] int GetProcessId(out uint pid);
        [PreserveSig] int IsSystemSoundsSession();
        [PreserveSig] int SetDuckingPreference([MarshalAs(UnmanagedType.Bool)] bool optOut);
    }

    [ComImport, Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface ISimpleAudioVolume
    {
        [PreserveSig] int SetMasterVolume(float level, ref Guid ctx);
        [PreserveSig] int GetMasterVolume(out float level);
        [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, ref Guid ctx);
        [PreserveSig] int GetMute([MarshalAs(UnmanagedType.Bool)] out bool mute);
    }
}
