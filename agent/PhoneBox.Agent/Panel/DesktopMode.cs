using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Windows.Forms;

namespace PhoneBox.Agent.Panel;

/// <summary>
/// Desktop mode: the panel as a window of its own on one monitor (PanelApp). The tray menu and Settings › General turn it on and
/// off, and Settings picks the monitor (empty = the monitor Windows maps the touch digitizer to).
/// </summary>
internal static class DesktopMode
{
    private static readonly string File_ = Path.Combine(AppPaths.ConfigDir, "desktop-mode.json");

    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern IntPtr FindWindow(string? cls, string title);
    [DllImport("user32.dll")] private static extern bool PostMessage(IntPtr hWnd, uint msg, IntPtr w, IntPtr l);

    public static bool IsOn => FindWindow(null, "PhoneBox panel") != IntPtr.Zero;

    /// <summary>The monitor chosen in Settings ("" = automatic).</summary>
    public static string SelectedMonitor
    {
        get
        {
            try { using var d = JsonDocument.Parse(System.IO.File.ReadAllText(File_)); return d.RootElement.TryGetProperty("monitor", out var m) ? m.GetString() ?? "" : ""; }
            catch { return ""; }
        }
        set
        {
            try { Directory.CreateDirectory(AppPaths.ConfigDir); System.IO.File.WriteAllText(File_, JsonSerializer.Serialize(new { monitor = value ?? "" })); } catch { }
        }
    }

    public static object Describe()
    {
        var touch = PanelApp.FindTouchScreen()?.DeviceName;
        var mapped = PanelApp.MappedTouchScreen()?.DeviceName;
        var target = Resolve()?.DeviceName;
        return new
        {
            on = IsOn,
            monitor = SelectedMonitor,
            auto = touch,
            target,
            // Windows sends the touch to another monitor (typically the main one: the finger then moves the cursor)
            touchMismatch = mapped is not null && target is not null && !mapped.Equals(target, StringComparison.OrdinalIgnoreCase),
            monitors = Screen.AllScreens.Select(s => new { id = s.DeviceName, width = s.Bounds.Width, height = s.Bounds.Height, primary = s.Primary, touch = s.DeviceName == touch }).ToArray(),
        };
    }

    private static Screen? Resolve()
    {
        var wanted = SelectedMonitor;
        if (wanted.Length > 0 && Screen.AllScreens.FirstOrDefault(s => s.DeviceName.Equals(wanted, StringComparison.OrdinalIgnoreCase)) is { } chosen) return chosen;
        return PanelApp.FindTouchScreen();
    }

    public static void Stop()
    {
        var w = FindWindow(null, "PhoneBox panel");
        if (w != IntPtr.Zero) PostMessage(w, 0x0010, IntPtr.Zero, IntPtr.Zero); // WM_CLOSE
    }

    public static void Start(int port)
    {
        if (IsOn) return;
        var screen = Resolve() ?? throw new InvalidOperationException("no second monitor");
        Process.Start(new ProcessStartInfo(Environment.ProcessPath!, $"--panel --display \"{screen.DeviceName}\" --port {port} --device monitor") { UseShellExecute = false, CreateNoWindow = true });
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DISPLAY_DEVICE
    {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public int StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern bool EnumDisplayDevices(string? device, uint index, ref DISPLAY_DEVICE dd, uint flags);

    /// <summary>
    /// Points the touch digitizer at the monitor of desktop mode: Windows keeps that assignment under HKLM, so the change runs in
    /// a PowerShell window started with administrator rights (Windows asks once). The script is the one in scripts/asignar-toque.ps1.
    /// </summary>
    public static void FixTouch()
    {
        var screen = Resolve() ?? throw new InvalidOperationException("no monitor");
        var dd = new DISPLAY_DEVICE { cb = Marshal.SizeOf<DISPLAY_DEVICE>() };
        if (!EnumDisplayDevices(screen.DeviceName, 0, ref dd, 1) || string.IsNullOrEmpty(dd.DeviceID)) throw new InvalidOperationException("monitor not identified");
        using var res = AppPaths.Resource("asignar-toque.ps1") ?? throw new FileNotFoundException("asignar-toque.ps1");
        Directory.CreateDirectory(AppPaths.ConfigDir);
        var script = Path.Combine(AppPaths.ConfigDir, "asignar-toque.ps1");
        using (var f = System.IO.File.Create(script)) res.CopyTo(f);
        var ps = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        Process.Start(new ProcessStartInfo(ps, $"-NoProfile -ExecutionPolicy Bypass -File \"{script}\" -TargetPath \"{dd.DeviceID}\" -Auto")
        { UseShellExecute = true, Verb = "runas", WindowStyle = ProcessWindowStyle.Hidden });
    }

    public static void Toggle(int port) { if (IsOn) Stop(); else Start(port); }

    /// <summary>Moves a running panel to the monitor chosen in the meantime.</summary>
    public static async Task RestartAsync(int port)
    {
        if (!IsOn) return;
        Stop();
        for (var i = 0; i < 20 && IsOn; i++) await Task.Delay(150);
        Start(port);
    }
}
