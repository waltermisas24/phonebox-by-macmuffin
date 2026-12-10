#nullable enable
using System.Drawing;
using System.Runtime.InteropServices;
using Microsoft.Web.WebView2.Core;

namespace PhoneBox.Agent.Panel;

/// <summary>
/// The touch panel as a program of its own: a window that shows the panel (http://127.0.0.1:port/panel/?device=...)
/// full screen on one monitor, takes the touch itself and hands it to the panel as real touch input.
/// It never takes the focus away from a game, does not move the mouse cursor and keeps the mouse out of that monitor.
/// Started as  PhoneBoxAgent.exe --panel --display \\.\DISPLAY2 [--port 8765] [--device monitor] [--multitouch] [--allow-mouse] [--gpu-priority touch|normal|high]
/// </summary>
internal static class PanelApp
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct POINTER_DEVICE_INFO { public uint displayOrientation; public IntPtr device; public int pointerDeviceType; public IntPtr monitor; public uint startingCursorId; public ushort maxActiveContacts; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 520)] public string productString; }
    [StructLayout(LayoutKind.Sequential)] struct DRECT { public int L, T, R, B; }
    [DllImport("user32.dll", SetLastError = true)] static extern bool GetPointerDevices(ref uint count, [Out] POINTER_DEVICE_INFO[]? devices);
    [DllImport("user32.dll")] static extern bool GetPointerDeviceRects(IntPtr device, out DRECT deviceRect, out DRECT displayRect);

    /// <summary>The monitor the touch digitizer is mapped to by Windows (the touch monitor), or the first monitor that is not the main one.</summary>
    public static Screen? FindTouchScreen()
    {
        var all = Screen.AllScreens;
        try
        {
            uint n = 0;
            if (GetPointerDevices(ref n, null) && n > 0)
            {
                var list = new POINTER_DEVICE_INFO[n];
                if (GetPointerDevices(ref n, list))
                    foreach (var d in list.Take((int)n))
                    {
                        if (d.pointerDeviceType != 3 && d.pointerDeviceType != 2) continue; // integrated or external touch
                        if (!GetPointerDeviceRects(d.device, out _, out var disp)) continue;
                        var cx = (disp.L + disp.R) / 2; var cy = (disp.T + disp.B) / 2;
                        var hit = all.FirstOrDefault(s => s.Bounds.Contains(cx, cy));
                        if (hit is { Primary: false }) return hit;
                    }
            }
        }
        catch { }
        return all.FirstOrDefault(s => !s.Primary);
    }

    public static void Run(string[] args)
    {
        string? Arg(string name) { var i = Array.IndexOf(args, name); return i >= 0 && i + 1 < args.Length ? args[i + 1] : null; }
        var device = Arg("--device") ?? "monitor";
        if (device.Length == 0 || device.Length > 32 || !device.All(char.IsAsciiLetterOrDigit)) return;
        using var single = new Mutex(true, "Local\\PhoneBoxPanelApp-" + device, out var first);
        if (!first) return;
        var port = int.TryParse(Arg("--port"), out var p) && p is > 0 and < 65536 ? p : 8765;
        Application.SetHighDpiMode(HighDpiMode.PerMonitorV2);
        Application.EnableVisualStyles();
        var boost = Arg("--gpu-priority") is { } gp && gp is "normal" or "high" ? gp : "touch";
        using var form = new PanelForm(Arg("--display"), port, device, args.Contains("--multitouch"), args.Contains("--allow-mouse"), boost);
        Application.Run(form);
    }
}

internal sealed class PanelForm : Form
{
    // ---- Win32 ----
    const int WM_MOUSEACTIVATE = 0x21, WM_POINTERACTIVATE = 0x24B;
    const int WM_POINTERUPDATE = 0x245, WM_POINTERDOWN = 0x246, WM_POINTERUP = 0x247, WM_POINTERENTER = 0x249, WM_POINTERLEAVE = 0x24A, WM_POINTERCAPTURECHANGED = 0x24C;
    const int WS_EX_NOACTIVATE = 0x08000000, WS_EX_TOOLWINDOW = 0x80, WS_EX_NOREDIRECTIONBITMAP = 0x00200000;
    const uint PT_TOUCH = 2;

    [StructLayout(LayoutKind.Sequential)] struct POINT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)]
    struct POINTER_INFO
    {
        public uint pointerType, pointerId, frameId, pointerFlags; public IntPtr sourceDevice, hwndTarget;
        public POINT ptPixelLocation, ptHimetricLocation, ptPixelLocationRaw, ptHimetricLocationRaw;
        public uint dwTime, historyCount; public int inputData; public uint dwKeyStates; public ulong performanceCount; public int buttonChangeType;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct POINTER_TOUCH_INFO { public POINTER_INFO pointerInfo; public uint touchFlags, touchMask; public RECT rcContact, rcContactRaw; public uint orientation, pressure; }

    [DllImport("user32.dll")] static extern bool GetPointerType(uint id, out uint type);
    [DllImport("user32.dll")] static extern bool GetPointerTouchInfo(uint id, out POINTER_TOUCH_INFO info);
    [DllImport("user32.dll")] static extern bool GetPointerDeviceRects(IntPtr device, out RECT deviceRect, out RECT displayRect);
    [DllImport("user32.dll")] static extern bool ScreenToClient(IntPtr h, ref POINT p);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint flags);
    [DllImport("user32.dll")] static extern bool GetClipCursor(out RECT r);
    [DllImport("user32.dll")] static extern bool ClipCursor(ref RECT r);
    [DllImport("user32.dll", EntryPoint = "ClipCursor")] static extern bool ClipCursorNone(IntPtr r);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct PROCESSENTRY32 { public uint dwSize, cntUsage, th32ProcessID; public IntPtr th32DefaultHeapID; public uint th32ModuleID, cntThreads, th32ParentProcessID; public int pcPriClassBase; public uint dwFlags; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string szExeFile; }
    [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr CreateToolhelp32Snapshot(uint flags, uint pid);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32FirstW(IntPtr snap, ref PROCESSENTRY32 e);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32NextW(IntPtr snap, ref PROCESSENTRY32 e);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("gdi32.dll")] static extern int D3DKMTSetProcessSchedulingPriorityClass(IntPtr process, int priorityClass);
    [DllImport("dcomp.dll")] static extern int DCompositionCreateDevice2(IntPtr renderingDevice, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out IDCompositionDevice device);

    [ComImport, Guid("C37EA93A-E7AA-450D-B16F-9746CB0407F3"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDCompositionDevice
    {
        void Commit();
        void WaitForCommitCompletion();
        void GetFrameStatistics(IntPtr statistics);
        void CreateTargetForHwnd(IntPtr hwnd, [MarshalAs(UnmanagedType.Bool)] bool topmost, [MarshalAs(UnmanagedType.Interface)] out IDCompositionTarget target);
        void CreateVisual([MarshalAs(UnmanagedType.Interface)] out IDCompositionVisual visual);
    }
    [ComImport, Guid("EACDD04C-117E-4E17-88F4-D1B12B0E3D89"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDCompositionTarget { void SetRoot([MarshalAs(UnmanagedType.Interface)] IDCompositionVisual visual); }
    [ComImport, Guid("4D93059D-097B-4651-9A60-F0F25116E2F3"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDCompositionVisual { }

    // ---- state ----
    readonly string? _display;
    readonly int _port;
    readonly string _device;
    readonly bool _multi, _allowMouse;
    readonly string _boostMode; // touch: higher GPU priority only while the panel is being touched; normal: never; high: always
    DateTime _lastTouch = DateTime.MinValue;
    bool _boosted;
    readonly System.Windows.Forms.Timer _tick = new() { Interval = 500 };
    CoreWebView2Environment? _env;
    CoreWebView2CompositionController? _cc;
    IDCompositionDevice? _dcomp;
    IDCompositionTarget? _target;
    IDCompositionVisual? _root;
    uint _activeId; // the one finger that counts unless --multitouch
    Rectangle _placed;
    DateTime _retryAt = DateTime.MaxValue;

    public PanelForm(string? display, int port, string device, bool multi, bool allowMouse, string boostMode)
    {
        _display = display; _port = port; _device = device; _multi = multi; _allowMouse = allowMouse; _boostMode = boostMode;
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        TopMost = true;
        StartPosition = FormStartPosition.Manual;
        BackColor = Color.Black;
        Text = "PhoneBox panel";
        _tick.Tick += (_, _) => OnTick();
    }

    protected override CreateParams CreateParams
    {
        get { var cp = base.CreateParams; cp.ExStyle |= WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW | WS_EX_NOREDIRECTIONBITMAP; return cp; }
    }
    protected override bool ShowWithoutActivation => true;

    Screen? Target()
    {
        var all = Screen.AllScreens;
        if (!string.IsNullOrEmpty(_display)) return all.FirstOrDefault(s => s.DeviceName.Equals(_display, StringComparison.OrdinalIgnoreCase));
        return PanelApp.FindTouchScreen();
    }

    protected override async void OnHandleCreated(EventArgs e)
    {
        base.OnHandleCreated(e);
        try { await InitAsync(); }
        catch (Exception ex) { try { File.AppendAllText(Path.Combine(Path.GetTempPath(), "phonebox-panel.log"), DateTime.Now + " " + ex + Environment.NewLine); } catch { } }
    }

    async Task InitAsync()
    {
        var data = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "PhoneBox", "panel-webview");
        Directory.CreateDirectory(data);
        _env = await CoreWebView2Environment.CreateAsync(null, data, new CoreWebView2EnvironmentOptions("--disable-features=Translate"));
        _cc = await _env.CreateCoreWebView2CompositionControllerAsync(Handle);

        // the panel is drawn through DirectComposition: the window itself gets the touch
        var iid = new Guid("C37EA93A-E7AA-450D-B16F-9746CB0407F3");
        Marshal.ThrowExceptionForHR(DCompositionCreateDevice2(IntPtr.Zero, ref iid, out _dcomp));
        _dcomp.CreateTargetForHwnd(Handle, true, out _target);
        _dcomp.CreateVisual(out _root);
        _target.SetRoot(_root);
        _cc.RootVisualTarget = _root;
        _dcomp.Commit();

        _cc.ShouldDetectMonitorScaleChanges = false;
        var web = _cc.CoreWebView2;
        var s = web.Settings;
        s.AreDefaultContextMenusEnabled = false;
        s.AreDevToolsEnabled = false;
        s.IsStatusBarEnabled = false;
        s.IsZoomControlEnabled = false;
        s.IsPinchZoomEnabled = false;
        s.IsSwipeNavigationEnabled = false;
        s.AreBrowserAcceleratorKeysEnabled = false;
        web.NavigationCompleted += (_, a) => { if (!a.IsSuccess) _retryAt = DateTime.UtcNow.AddSeconds(3); };
        web.ProcessFailed += (_, _) => _retryAt = DateTime.UtcNow.AddSeconds(2);
        Fit();
        _cc.IsVisible = true;
        web.Navigate($"http://127.0.0.1:{_port}/panel/?device={_device}");
        _tick.Start();
        OnTick();
    }

    void Fit()
    {
        if (_cc is null) return;
        _cc.RasterizationScale = DeviceDpi / 96.0;
        _cc.Bounds = new Rectangle(0, 0, ClientSize.Width, ClientSize.Height);
    }

    void OnTick()
    {
        var t = Target();
        if (t is null) { if (Visible) Hide(); return; }
        var b = t.Bounds;
        if (!Visible || _placed != b || Bounds != b)
        {
            _placed = b;
            Show();
            SetWindowPos(Handle, new IntPtr(-1), b.X, b.Y, b.Width, b.Height, 0x10 | 0x40); // topmost, not activated
            Fit();
        }
        else SetWindowPos(Handle, new IntPtr(-1), 0, 0, 0, 0, 0x10 | 0x2 | 0x1); // keep on top
        if (DateTime.UtcNow >= _retryAt && _cc is not null) { _retryAt = DateTime.MaxValue; _cc.CoreWebView2.Reload(); }
        if (!_allowMouse) KeepMouseOut(t);
        var want = _boostMode == "high" || (_boostMode == "touch" && (DateTime.UtcNow - _lastTouch).TotalSeconds < 4);
        if (want != _boosted || (want && _ticks % 10 == 0) || (_boostMode == "normal" && _ticks % 20 == 0)) { _boosted = want; SetPanelPriority(want); }
        _ticks++;
    }

    /// <summary>The mouse stays on the other monitors; if a game already limited it to its window, the game wins.</summary>
    static void KeepMouseOut(Screen touch)
    {
        var others = Screen.AllScreens.Where(s => s.DeviceName != touch.DeviceName).Select(s => s.Bounds).ToArray();
        if (others.Length == 0) return;
        var want = new RECT { L = others.Min(r => r.Left), T = others.Min(r => r.Top), R = others.Max(r => r.Right), B = others.Max(r => r.Bottom) };
        var tb = touch.Bounds;
        if (tb.Left < want.R && tb.Right > want.L && tb.Top < want.B && tb.Bottom > want.T) return; // the touch monitor is in the middle: nothing to clip
        var v = SystemInformation.VirtualScreen;
        if (!GetClipCursor(out var cur)) return;
        var free = cur.L == v.Left && cur.T == v.Top && cur.R == v.Right && cur.B == v.Bottom;
        var ours = cur.L == want.L && cur.T == want.T && cur.R == want.R && cur.B == want.B;
        if (free && !ours) ClipCursor(ref want);
    }

    void ReleaseMouse()
    {
        var t = Target();
        if (t is null || !GetClipCursor(out var cur)) return;
        var others = Screen.AllScreens.Where(s => s.DeviceName != t.DeviceName).Select(s => s.Bounds).ToArray();
        if (others.Length == 0) return;
        if (cur.L == others.Min(r => r.Left) && cur.T == others.Min(r => r.Top) && cur.R == others.Max(r => r.Right) && cur.B == others.Max(r => r.Bottom)) ClipCursorNone(IntPtr.Zero);
    }

    /// <summary>
    /// While a game takes the whole GPU the panel's frames wait for their turn and scrolling stutters. So that the game stays
    /// the priority, the panel's own browser processes only get a higher GPU and CPU priority while a finger is on the panel
    /// (and a few seconds after); the rest of the time they run at normal priority.
    /// </summary>
    void SetPanelPriority(bool high)
    {
        if (_cc is null) return;
        uint root;
        try { root = _cc.CoreWebView2.BrowserProcessId; } catch { return; }
        var parents = new Dictionary<uint, uint>();
        var snap = CreateToolhelp32Snapshot(0x2, 0);
        if (snap == IntPtr.Zero || snap == new IntPtr(-1)) return;
        try
        {
            var e = new PROCESSENTRY32 { dwSize = (uint)Marshal.SizeOf<PROCESSENTRY32>() };
            for (var ok = Process32FirstW(snap, ref e); ok; ok = Process32NextW(snap, ref e)) parents[e.th32ProcessID] = e.th32ParentProcessID;
        }
        finally { CloseHandle(snap); }
        var mine = new HashSet<uint> { root };
        for (var grew = true; grew;)
        {
            grew = false;
            foreach (var (pid, parent) in parents) if (!mine.Contains(pid) && mine.Contains(parent)) { mine.Add(pid); grew = true; }
        }
        foreach (var pid in mine)
        {
            try
            {
                using var proc = System.Diagnostics.Process.GetProcessById((int)pid);
                D3DKMTSetProcessSchedulingPriorityClass(proc.Handle, high ? 4 : 2); // D3DKMT_SCHEDULINGPRIORITYCLASS_HIGH / NORMAL
                proc.PriorityClass = high ? System.Diagnostics.ProcessPriorityClass.AboveNormal : System.Diagnostics.ProcessPriorityClass.Normal;
            }
            catch { }
        }
    }

    int _ticks;

    protected override void OnResize(EventArgs e) { base.OnResize(e); Fit(); }

    protected override void OnFormClosed(FormClosedEventArgs e)
    {
        _tick.Stop();
        ReleaseMouse();
        try { _cc?.Close(); } catch { }
        base.OnFormClosed(e);
    }

    protected override void WndProc(ref Message m)
    {
        switch (m.Msg)
        {
            case WM_MOUSEACTIVATE: m.Result = (IntPtr)3; return;   // MA_NOACTIVATE
            case WM_POINTERACTIVATE: m.Result = (IntPtr)3; return; // PA_NOACTIVATE
            case WM_POINTERDOWN:
            case WM_POINTERUPDATE:
            case WM_POINTERUP:
            case WM_POINTERENTER:
            case WM_POINTERLEAVE:
            case WM_POINTERCAPTURECHANGED:
                if (HandlePointer(ref m)) return;
                break;
        }
        base.WndProc(ref m);
    }

    /// <summary>Touch goes to the panel as it is; returning without DefWindowProc keeps Windows from turning it into mouse input.</summary>
    bool HandlePointer(ref Message m)
    {
        var id = (uint)((long)m.WParam & 0xFFFF);
        if (!GetPointerType(id, out var type) || type != PT_TOUCH || _cc is null || _env is null) return false;
        _lastTouch = DateTime.UtcNow;
        if (!_multi && m.Msg == WM_POINTERDOWN && _activeId != 0 && _activeId != id) { m.Result = IntPtr.Zero; return true; }  // a second finger is ignored
        if (!_multi && m.Msg != WM_POINTERDOWN && _activeId != 0 && _activeId != id) { m.Result = IntPtr.Zero; return true; }
        if (m.Msg == WM_POINTERDOWN && _activeId == 0) _activeId = id;
        if (m.Msg is WM_POINTERUP or WM_POINTERCAPTURECHANGED && _activeId == id) _activeId = 0;

        CoreWebView2PointerEventKind kind = m.Msg switch
        {
            WM_POINTERDOWN => CoreWebView2PointerEventKind.Down,
            WM_POINTERUP => CoreWebView2PointerEventKind.Up,
            WM_POINTERENTER => CoreWebView2PointerEventKind.Enter,
            WM_POINTERLEAVE => CoreWebView2PointerEventKind.Leave,
            _ => CoreWebView2PointerEventKind.Update,
        };
        if (m.Msg == WM_POINTERCAPTURECHANGED) { m.Result = IntPtr.Zero; return true; }
        if (!GetPointerTouchInfo(id, out var ti)) { m.Result = IntPtr.Zero; return true; }
        var pi = ti.pointerInfo;
        var info = _env.CreateCoreWebView2PointerInfo();
        info.PointerKind = pi.pointerType;
        info.PointerId = pi.pointerId;
        info.FrameId = pi.frameId;
        info.PointerFlags = pi.pointerFlags;
        if (GetPointerDeviceRects(pi.sourceDevice, out var dev, out var disp))
        {
            info.PointerDeviceRect = Rectangle.FromLTRB(dev.L, dev.T, dev.R, dev.B);
            info.DisplayRect = Rectangle.FromLTRB(disp.L, disp.T, disp.R, disp.B);
        }
        info.PixelLocation = ToClient(pi.ptPixelLocation);
        info.PixelLocationRaw = ToClient(pi.ptPixelLocationRaw);
        info.HimetricLocation = new Point(pi.ptHimetricLocation.X, pi.ptHimetricLocation.Y);
        info.HimetricLocationRaw = new Point(pi.ptHimetricLocationRaw.X, pi.ptHimetricLocationRaw.Y);
        info.Time = pi.dwTime;
        info.HistoryCount = pi.historyCount;
        info.InputData = pi.inputData;
        info.KeyStates = pi.dwKeyStates;
        info.PerformanceCount = pi.performanceCount;
        info.ButtonChangeKind = pi.buttonChangeType;
        info.TouchFlags = ti.touchFlags;
        info.TouchMask = ti.touchMask;
        info.TouchContact = ToClient(ti.rcContact);
        info.TouchContactRaw = ToClient(ti.rcContactRaw);
        info.TouchOrientation = ti.orientation;
        info.TouchPressure = ti.pressure;
        try { _cc.SendPointerInput(kind, info); } catch { }
        m.Result = IntPtr.Zero;
        return true;
    }

    Point ToClient(POINT p) { ScreenToClient(Handle, ref p); return new Point(p.X, p.Y); }
    Rectangle ToClient(RECT r)
    {
        var a = new POINT { X = r.L, Y = r.T }; var b = new POINT { X = r.R, Y = r.B };
        ScreenToClient(Handle, ref a); ScreenToClient(Handle, ref b);
        return Rectangle.FromLTRB(a.X, a.Y, b.X, b.Y);
    }
}
