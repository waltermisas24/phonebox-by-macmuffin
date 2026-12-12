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

    /// <summary>The monitor Windows maps the touch digitizer to, main one included (null: no touch device, or its monitor is not found).</summary>
    public static Screen? MappedTouchScreen()
    {
        try
        {
            uint n = 0;
            if (!GetPointerDevices(ref n, null) || n == 0) return null;
            var list = new POINTER_DEVICE_INFO[n];
            if (!GetPointerDevices(ref n, list)) return null;
            foreach (var d in list.Take((int)n))
            {
                if (d.pointerDeviceType != 3 && d.pointerDeviceType != 2) continue; // integrated or external touch
                if (!GetPointerDeviceRects(d.device, out _, out var disp)) continue;
                var cx = (disp.L + disp.R) / 2; var cy = (disp.T + disp.B) / 2;
                var hit = Screen.AllScreens.FirstOrDefault(s => s.Bounds.Contains(cx, cy));
                if (hit is not null) return hit;
            }
        }
        catch { }
        return null;
    }

    /// <summary>The monitor the touch digitizer is mapped to by Windows (the touch monitor), or the first monitor that is not the main one.</summary>
    public static Screen? FindTouchScreen()
    {
        if (MappedTouchScreen() is { Primary: false } mapped) return mapped;
        return Screen.AllScreens.FirstOrDefault(s => !s.Primary);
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
        try { var forced = File.ReadAllText(Path.Combine(Path.GetTempPath(), "phonebox-gpu-priority.txt")).Trim(); if (forced is "normal" or "high" or "touch") boost = forced; } catch { } // diagnosis only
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

    // The shell's own gestures (a swipe from the bottom edge shows the taskbar) are switched off for this window, the way a
    // full-screen app asks for it: the window property System.EdgeGesture.DisableTouchWhenFullscreen.
    [StructLayout(LayoutKind.Sequential)] struct PROPERTYKEY { public Guid fmtid; public uint pid; }
    [StructLayout(LayoutKind.Explicit, Size = 24)] struct PROPVARIANT { [FieldOffset(0)] public ushort vt; [FieldOffset(8)] public short boolVal; }
    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPropertyStore
    {
        int GetCount(out uint count);
        int GetAt(uint i, out PROPERTYKEY key);
        int GetValue(ref PROPERTYKEY key, out PROPVARIANT value);
        int SetValue(ref PROPERTYKEY key, ref PROPVARIANT value);
        int Commit();
    }
    [DllImport("shell32.dll")] static extern int SHGetPropertyStoreForWindow(IntPtr hwnd, ref Guid riid, [MarshalAs(UnmanagedType.Interface)] out IPropertyStore store);

    void DisableEdgeSwipe()
    {
        try
        {
            var iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99");
            if (SHGetPropertyStoreForWindow(Handle, ref iid, out var store) != 0) return;
            var key = new PROPERTYKEY { fmtid = new Guid("32CE38B2-2C9A-41B1-9BC5-B3784394AA44"), pid = 2 };
            var val = new PROPVARIANT { vt = 11 /* VT_BOOL */, boolVal = -1 };
            store.SetValue(ref key, ref val);
            store.Commit();
        }
        catch { }
    }

    protected override async void OnHandleCreated(EventArgs e)
    {
        base.OnHandleCreated(e);
        DisableEdgeSwipe();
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
        web.ProcessFailed += (_, a) =>
        {
            // a page or renderer that fails is reloaded; a browser process that is gone takes the web view with it
            if (a.ProcessFailedKind == CoreWebView2ProcessFailedKind.BrowserProcessExited) Relaunch("browser process exited");
            else _retryAt = DateTime.UtcNow.AddSeconds(2);
        };
        // Diagnosis only (a marker file in the temp folder): frame times of the panel, one line per second.
        if (File.Exists(Path.Combine(Path.GetTempPath(), "phonebox-perf.on")))
        {
            await web.AddScriptToExecuteOnDocumentCreatedAsync(@"(function(){var last=0,d=[],t0=performance.now();function f(n){if(last)d.push(n-last);last=n;if(n-t0>=1000){d.sort(function(a,b){return a-b});var c=d.length,p=function(q){return c?d[Math.min(c-1,Math.floor(c*q))]:0};window.chrome.webview.postMessage(JSON.stringify({fps:c,p50:p(.5),p95:p(.95),max:c?d[c-1]:0,over33:d.filter(function(x){return x>33}).length,over50:d.filter(function(x){return x>50}).length}));d=[];t0=n}requestAnimationFrame(f)}requestAnimationFrame(f)})();");
            web.WebMessageReceived += (_, a) => { try { File.AppendAllText(Path.Combine(Path.GetTempPath(), "phonebox-frames.log"), Environment.TickCount64 + " " + a.TryGetWebMessageAsString() + Environment.NewLine); } catch { } };
        }
        Fit();
        _cc.IsVisible = true;
        web.Navigate($"http://127.0.0.1:{_port}/panel/?device={_device}");
        _tick.Start();
        OnTick();
    }

    void Fit()
    {
        if (_cc is null) return;
        try
        {
            _cc.RasterizationScale = DeviceDpi / 96.0;
            _cc.Bounds = new Rectangle(0, 0, ClientSize.Width, ClientSize.Height);
        }
        catch (Exception ex) when (ex is InvalidOperationException or COMException) { Relaunch(ex.Message); }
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
        if (DateTime.UtcNow >= _retryAt && _cc is not null)
        {
            _retryAt = DateTime.MaxValue;
            try { _cc.CoreWebView2.Reload(); }
            catch (Exception ex) { Relaunch(ex.Message); return; } // the web view is disposed
        }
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
        if (tb.Left < want.R && tb.Right > want.L && tb.Top < want.B && tb.Bottom > want.T)
        {
            // the touch monitor sits inside the area of the others (below or between them): one clip rectangle cannot leave it out,
            // so the mouse is pushed back at the edge by a hook
            MouseGuard.Block(tb, others);
            return;
        }
        MouseGuard.Ensure(Rectangle.Empty, others); // no blocking, but the mouse position is kept for the touch
        var v = SystemInformation.VirtualScreen;
        if (!GetClipCursor(out var cur)) return;
        var free = cur.L == v.Left && cur.T == v.Top && cur.R == v.Right && cur.B == v.Bottom;
        var ours = cur.L == want.L && cur.T == want.T && cur.R == want.R && cur.B == want.B;
        if (free && !ours) ClipCursor(ref want);
    }

    void ReleaseMouse()
    {
        MouseGuard.Release();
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
    bool _relaunching;
    readonly DateTime _startedAt = DateTime.UtcNow;

    /// <summary>A web view whose browser is gone cannot be brought back: a fresh panel process takes over and this one closes.</summary>
    void Relaunch(string why)
    {
        if (_relaunching) return;
        _relaunching = true;
        _tick.Stop();
        try { File.AppendAllText(Path.Combine(Path.GetTempPath(), "phonebox-panel.log"), DateTime.Now + " relaunch: " + why + Environment.NewLine); } catch { }
        // one that failed right after starting waits longer, so a browser that cannot start is not retried in a tight loop
        var wait = new System.Windows.Forms.Timer { Interval = DateTime.UtcNow - _startedAt < TimeSpan.FromSeconds(30) ? 15_000 : 2_000 };
        wait.Tick += (_, _) =>
        {
            wait.Stop();
            var again = new System.Diagnostics.ProcessStartInfo(Environment.ProcessPath!) { UseShellExecute = false };
            foreach (var arg in Environment.GetCommandLineArgs().Skip(1)) again.ArgumentList.Add(arg);
            System.Diagnostics.Process.Start(again)?.Dispose();
            Close();
        };
        wait.Start();
    }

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
        MouseGuard.RestoreCursor();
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
        MouseGuard.RestoreCursor();
        if (m.Msg is WM_POINTERDOWN or WM_POINTERUP) BeginInvoke(MouseGuard.RestoreCursor); // once more after Windows has finished the message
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

/// <summary>
/// Keeps the mouse out of one monitor that is not at the edge of the desktop (a clip rectangle cannot do that): a low-level mouse hook
/// moves a pointer that would enter the monitor back to the nearest point that is on another monitor. Runs on the panel's UI thread.
/// </summary>
internal static class MouseGuard
{
    [StructLayout(LayoutKind.Sequential)] struct PT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct MSLL { public PT pt; public uint mouseData, flags, time; public IntPtr extra; }
    delegate IntPtr HookProc(int code, IntPtr w, IntPtr l);
    [DllImport("user32.dll", SetLastError = true)] static extern IntPtr SetWindowsHookEx(int id, HookProc fn, IntPtr module, uint thread);
    [DllImport("user32.dll")] static extern bool UnhookWindowsHookEx(IntPtr hook);
    [DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr hook, int code, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] static extern bool GetCursorPos(out PT p);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr GetModuleHandle(string? name);

    static IntPtr _hook;
    static HookProc? _proc; // kept alive for as long as the hook is installed
    static Rectangle _block;
    static Rectangle[] _others = [];
    static int _gx, _gy; static bool _have; // where the mouse last was outside the touch monitor

    /// <summary>Windows moves the cursor to the finger on a touch: put it back where the mouse had it.</summary>
    public static void RestoreCursor()
    {
        if (!_have || !GetCursorPos(out var p)) return;
        if (p.X != _gx || p.Y != _gy) SetCursorPos(_gx, _gy);
    }

    public static void Block(Rectangle block, Rectangle[] others)
    {
        Ensure(block, others);
    }

    public static void Ensure(Rectangle block, Rectangle[] others)
    {
        _block = block; _others = others;
        if (_hook == IntPtr.Zero)
        {
            _proc = Callback;
            _hook = SetWindowsHookEx(14, _proc, GetModuleHandle(null), 0); // WH_MOUSE_LL
        }
        if (GetCursorPos(out var p))
        {
            if (!block.IsEmpty && block.Contains(p.X, p.Y)) { var o = Outside(p.X, p.Y); SetCursorPos(o.X, o.Y); }
            else if (!_have) { _gx = p.X; _gy = p.Y; _have = true; }
        }
    }

    public static void Release()
    {
        if (_hook == IntPtr.Zero) return;
        UnhookWindowsHookEx(_hook);
        _hook = IntPtr.Zero; _proc = null;
    }

    /// <summary>The nearest point outside the blocked monitor that lies on one of the other monitors.</summary>
    static Point Outside(int x, int y)
    {
        var b = _block;
        Point[] c = [new(b.Left - 1, Math.Clamp(y, b.Top, b.Bottom - 1)), new(b.Right, Math.Clamp(y, b.Top, b.Bottom - 1)), new(Math.Clamp(x, b.Left, b.Right - 1), b.Top - 1), new(Math.Clamp(x, b.Left, b.Right - 1), b.Bottom)];
        Point? best = null; var bestD = long.MaxValue;
        foreach (var q in c)
        {
            if (!_others.Any(r => r.Contains(q))) continue;
            // closest to where the mouse really was (not to where Windows just put it), so the cursor stays at the edge it came from
            int rx = _have ? _gx : x, ry = _have ? _gy : y;
            long d = (long)(q.X - rx) * (q.X - rx) + (long)(q.Y - ry) * (q.Y - ry);
            if (d < bestD) { bestD = d; best = q; }
        }
        return best ?? new Point(b.Left - 1, b.Top - 1);
    }

    static IntPtr Callback(int code, IntPtr w, IntPtr l)
    {
        if (code >= 0)
        {
            var m = Marshal.PtrToStructure<MSLL>(l);
            if (!_block.Contains(m.pt.X, m.pt.Y)) { _gx = m.pt.X; _gy = m.pt.Y; _have = true; }
            if (_block.Contains(m.pt.X, m.pt.Y))
            {
                // a finger on the touch monitor is promoted by Windows to mouse input: drop it and leave the cursor where it was
                var fromTouch = (m.flags & 1) != 0 || ((long)m.extra & 0xFFFFFF00L) == 0xFF515700L;
                if (!fromTouch) { var o = Outside(m.pt.X, m.pt.Y); SetCursorPos(o.X, o.Y); }
                return (IntPtr)1;
            }
        }
        return CallNextHookEx(_hook, code, w, l);
    }
}
