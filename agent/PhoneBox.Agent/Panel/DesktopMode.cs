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
        return new
        {
            on = IsOn,
            monitor = SelectedMonitor,
            auto = touch,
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
