<#
.SYNOPSIS
  Deja el panel de PhoneBox en pantalla completa en un monitor concreto (por ejemplo un monitor portatil tactil),
  sin robar nunca el foco al juego o programa que estes usando en otra pantalla.

.DESCRIPTION
  El panel es una pagina del propio programa (http://127.0.0.1:8765/panel/). Este script la abre con Edge en modo quiosco
  (pantalla completa, sin barras ni menus), la fija en el monitor elegido y la marca como ventana que NO se activa:
  tocarla no le quita el foco a otra ventana (un juego, por ejemplo), no aparece en la barra de tareas ni en Alt+Tab y
  queda por encima de la barra de Windows de ese monitor. Un vigilante escondido la vuelve a abrir si se cierra y la
  recoloca si el monitor se reconecta. Usa un perfil de Edge aparte; no toca tu Edge normal. No pide administrador.

    .\abrir-panel-monitor.ps1 -List                 muestra los monitores, con su numero y nombre
    .\abrir-panel-monitor.ps1 -Monitor 2            lo abre en el monitor 2 (queda en segundo plano)
    .\abrir-panel-monitor.ps1 -Monitor 2 -Install   ademas lo deja abriendose solo al iniciar sesion
    .\abrir-panel-monitor.ps1 -Stop                 lo cierra (panel y vigilante)
    .\abrir-panel-monitor.ps1 -Toggle               modo tactil: si esta abierto lo cierra, si no lo abre (usa el monitor guardado)
    .\abrir-panel-monitor.ps1 -Monitor 2 -Shortcut  crea en el escritorio el acceso 'Modo tactil PhoneBox' (-Toggle)
    .\abrir-panel-monitor.ps1 -Uninstall            quita el arranque automatico

.PARAMETER Monitor
  Numero del monitor segun -List. Por defecto, el primero que no sea el principal.
.PARAMETER Display
  Nombre del monitor segun -List (por ejemplo \\.\DISPLAY3). Con -Install se guarda este nombre, que es mas estable que el numero.
.PARAMETER AllowMouse
  Deja que el raton tambien entre al monitor tactil (por defecto no entra: ahi solo va el toque).
.PARAMETER MultiTouch
  Permite varios dedos a la vez (pellizco). Por defecto solo cuenta el primer dedo: un pulgar apoyado en la pantalla no abre la vista de paginas sin querer.
.PARAMETER Device
  Nombre del dispositivo en PhoneBox (Ajustes > Telefonos): tiene sus propias paginas. Letras y numeros.
.PARAMETER DryRun
  Solo muestra lo que haria.
#>
param(
    [switch]$List,
    [int]$Monitor = -1,
    [string]$Display = '',
    [switch]$Install,
    [switch]$Uninstall,
    [switch]$Stop,
    [switch]$DryRun,
    [switch]$Supervise,
    [switch]$AllowMouse,
    [switch]$Overlay,
    [switch]$MultiTouch,
    [switch]$Toggle,
    [switch]$Shortcut,
    [string]$Device = 'monitor',
    [int]$Port = 8765
)
$ErrorActionPreference = 'Stop'
if ($Device -notmatch '^[A-Za-z0-9]{1,32}$') { throw 'Device: solo letras y numeros, hasta 32.' }

Add-Type -AssemblyName System.Windows.Forms
Add-Type @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class PbWin {
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder sb, int n);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint flags);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] static extern bool GetClipCursor(out RECT r);
    [DllImport("user32.dll")] static extern bool ClipCursor(ref RECT r);
    [DllImport("user32.dll", EntryPoint = "ClipCursor")] static extern bool ClipCursorNone(IntPtr r);

    // Suelta el raton si lo tenemos limitado a este rectangulo (al apagar el modo tactil).
    public static void ReleaseMouse(int l, int t, int r, int b) {
        RECT cur; if (!GetClipCursor(out cur)) return;
        if (cur.L == l && cur.T == t && cur.R == r && cur.B == b) ClipCursorNone(IntPtr.Zero);
    }

    // Mantiene el raton dentro del rectangulo dado (el escritorio sin el monitor tactil) sin pisar a un juego que ya
    // lo haya limitado a su ventana: solo actua si el raton esta libre (limitado al escritorio entero) o ya a nuestro rectangulo.
    public static void KeepMouseIn(int l, int t, int r, int b, int vl, int vt, int vr, int vb) {
        RECT cur; if (!GetClipCursor(out cur)) return;
        bool free = cur.L == vl && cur.T == vt && cur.R == vr && cur.B == vb;
        bool ours = cur.L == l && cur.T == t && cur.R == r && cur.B == b;
        if (!free || ours) return;
        RECT want = new RECT { L = l, T = t, R = r, B = b };
        ClipCursor(ref want);
    }

    const int GWL_EXSTYLE = -20;
    const int WS_EX_NOACTIVATE = 0x08000000, WS_EX_TOOLWINDOW = 0x80, WS_EX_APPWINDOW = 0x40000;

    // La ventana principal de Edge (la mas grande y visible) entre los procesos dados.
    public static IntPtr Find(uint[] pids) {
        var set = new HashSet<uint>(pids);
        IntPtr best = IntPtr.Zero; long bestArea = 0;
        EnumWindows((h, l) => {
            uint pid; GetWindowThreadProcessId(h, out pid);
            if (!set.Contains(pid) || !IsWindowVisible(h)) return true;
            var sb = new StringBuilder(64); GetClassName(h, sb, 64);
            if (sb.ToString() != "Chrome_WidgetWin_1") return true;
            RECT r; GetWindowRect(h, out r);
            long area = (long)(r.R - r.L) * (r.B - r.T);
            if (area > bestArea) { bestArea = area; best = h; }
            return true;
        }, IntPtr.Zero);
        return best;
    }

    // true si la ventana no esta ya como debe: en el monitor, sin activarse, sin barra de tareas.
    public static bool NeedsPin(IntPtr h, int x, int y, int w, int hh) {
        RECT r; GetWindowRect(h, out r);
        int ex = GetWindowLong(h, GWL_EXSTYLE);
        bool style = (ex & WS_EX_NOACTIVATE) != 0 && (ex & WS_EX_TOOLWINDOW) != 0 && (ex & WS_EX_APPWINDOW) == 0;
        return !style || r.L != x || r.T != y || (r.R - r.L) != w || (r.B - r.T) != hh;
    }

    // Que tocarla no la active (no le quita el foco al juego), que no salga en la barra de tareas y que quede encima.
    public static void Pin(IntPtr h, int x, int y, int w, int hh) {
        ShowWindow(h, 4); // SW_SHOWNOACTIVATE
        int ex = GetWindowLong(h, GWL_EXSTYLE);
        SetWindowLong(h, GWL_EXSTYLE, (ex | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW) & ~WS_EX_APPWINDOW);
        // HWND_TOPMOST; SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW
        SetWindowPos(h, new IntPtr(-1), x, y, w, hh, 0x10 | 0x20 | 0x40);
    }
}
'@
[void][PbWin]::SetProcessDPIAware()   # pixeles reales, tambien con monitores a distinta escala

$dir = Join-Path $env:LOCALAPPDATA 'PhoneBox'
$profile = Join-Path $dir 'panel-perfil'
$link = Join-Path ([Environment]::GetFolderPath('Startup')) 'PhoneBox panel.lnk'
$screens = @([Windows.Forms.Screen]::AllScreens)

if ($List) {
    for ($i = 0; $i -lt $screens.Count; $i++) {
        $s = $screens[$i]
        '{0}: {1}x{2} en ({3},{4})  {5}{6}' -f $i, $s.Bounds.Width, $s.Bounds.Height, $s.Bounds.X, $s.Bounds.Y, $s.DeviceName, $(if ($s.Primary) { '  [principal]' } else { '' })
    }
    return
}

function Get-PanelProcesses {
    # los procesos de Edge de nuestro perfil y los vigilantes de este script (excluyendose a si mismo)
    $edge = @(Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($profile) })
    $watch = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -match 'abrir-panel-monitor' -and $_.CommandLine -match '-Supervise|-Overlay' })
    [pscustomobject]@{ Edge = $edge; Watchers = $watch }
}

$cfgFile = Join-Path $dir 'panel-monitor.json'
if ($Toggle) {
    # modo tactil: el mismo acceso lo enciende y lo apaga; usa el monitor guardado la ultima vez
    if (Test-Path $cfgFile) {
        $c = Get-Content $cfgFile -Raw | ConvertFrom-Json
        if (-not $Display -and $Monitor -lt 0) { $Display = [string]$c.display }
        if ($c.device) { $Device = [string]$c.device }
        if ($c.port) { $Port = [int]$c.port }
    }
    if ((Get-PanelProcesses).Watchers.Count -gt 0) { $Stop = $true }
}
if ($Stop) {
    $p = Get-PanelProcesses
    foreach ($w in $p.Watchers) { Stop-Process -Id $w.ProcessId -Force -ErrorAction SilentlyContinue }
    # el limite del raton no se quita solo al cerrar el vigilante
    $tt = if ($Display) { $screens | Where-Object { $_.DeviceName -eq $Display } | Select-Object -First 1 } elseif ($Monitor -ge 0 -and $Monitor -lt $screens.Count) { $screens[$Monitor] } else { $screens | Where-Object { -not $_.Primary } | Select-Object -First 1 }
    if ($tt) {
        $o = @($screens | Where-Object { $_.DeviceName -ne $tt.DeviceName })
        if ($o.Count -gt 0) {
            [PbWin]::ReleaseMouse(($o | ForEach-Object { $_.Bounds.Left } | Measure-Object -Minimum).Minimum, ($o | ForEach-Object { $_.Bounds.Top } | Measure-Object -Minimum).Minimum,
                ($o | ForEach-Object { $_.Bounds.Right } | Measure-Object -Maximum).Maximum, ($o | ForEach-Object { $_.Bounds.Bottom } | Measure-Object -Maximum).Maximum)
        }
    }
    foreach ($e in $p.Edge) { Stop-Process -Id $e.ProcessId -Force -ErrorAction SilentlyContinue }
    Write-Host "Panel cerrado ($($p.Watchers.Count) vigilante(s), $($p.Edge.Count) proceso(s) de Edge)."
    return
}
if ($Uninstall) {
    Remove-Item $link -ErrorAction SilentlyContinue
    Write-Host 'Arranque automatico del panel quitado. (Para cerrar el panel ahora: -Stop)'
    return
}

function Resolve-Target {
    $all = @([Windows.Forms.Screen]::AllScreens)
    if ($Display) { return $all | Where-Object { $_.DeviceName -eq $Display } | Select-Object -First 1 }
    if ($Monitor -ge 0) { if ($Monitor -lt $all.Count) { return $all[$Monitor] } else { return $null } }
    return $all | Where-Object { -not $_.Primary } | Select-Object -First 1
}

$browser = @(
    "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $browser) { throw 'No encontre Microsoft Edge (viene con Windows 10/11).' }
$url = "http://127.0.0.1:$Port/panel/?device=$Device"

function Get-EdgeArgs($b) {
    @('--kiosk', $url, '--edge-kiosk-type=fullscreen', "--user-data-dir=`"$profile`"", "--window-position=$($b.X),$($b.Y)",
      '--no-first-run', '--no-default-browser-check', '--disable-pinch', '--overscroll-history-navigation=0',
      '--disable-features=Translate', '--noerrdialogs', '--disable-session-crashed-bubble', '--remote-debugging-port=0')
}

# ---- Capa tactil (escondida) ----
# Windows activa la ventana que se toca y convierte el toque en movimiento de raton: un juego se minimiza y el cursor
# salta. Esta capa transparente recibe el toque ella sola (no se activa y, al tratar el toque como toque, Windows no lo
# convierte en raton) y se lo pasa al panel por el protocolo de depuracion de Edge (solo en 127.0.0.1).
if ($Overlay) {
    $om = New-Object Threading.Mutex($false, "Local\PhoneBoxPanelTouch-$Device")
    if (-not $om.WaitOne(0)) { return }
    Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Net;
using System.Net.WebSockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

public class TouchOverlay : Form {
    [StructLayout(LayoutKind.Sequential)] struct PT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct PINFO {
        public int type; public uint id, frame, flags; public IntPtr dev, hwnd;
        public PT px, him, pxRaw, himRaw; public uint time, hist; public int input; public uint keys; public ulong perf; public int btn;
    }
    [DllImport("user32.dll")] static extern bool GetPointerType(uint id, out int t);
    [DllImport("user32.dll")] static extern bool GetPointerInfo(uint id, out PINFO p);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint f);

    string profile; ClientWebSocket ws; double dpr = 1; int cmd = 10; bool multi;
    SortedDictionary<uint, PT> pts = new SortedDictionary<uint, PT>();
    System.Collections.Concurrent.BlockingCollection<string> queue = new System.Collections.Concurrent.BlockingCollection<string>(2000);
    double lastTs = 0;
    // Deslizar de lado para cambiar de pagina: lo decide esta capa (ver Gesto*), no el desplazamiento del navegador.
    bool gAct; int gx, gy, gLastX; uint gt; int gState; int gQueryId; volatile int gSwipeOk = -1; // gState: 0 sin decidir, 1 de lado (pagina), 2 otro

    public TouchOverlay(string profileDir, bool multiTouch) {
        profile = profileDir; multi = multiTouch;
        Thread sender = new Thread(SendLoop); sender.IsBackground = true; sender.Start();
        FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; TopMost = true;
        StartPosition = FormStartPosition.Manual; BackColor = Color.Black; Opacity = 0.01;
    }
    protected override CreateParams CreateParams { get { CreateParams cp = base.CreateParams; cp.ExStyle |= 0x08000000 | 0x80; return cp; } }
    protected override bool ShowWithoutActivation { get { return true; } }

    public void Place(int x, int y, int w, int h) {
        SetWindowPos(Handle, new IntPtr(-1), x, y, w, h, 0x10 | 0x40); // topmost, sin activar
    }
    public bool Connected { get { return ws != null && ws.State == WebSocketState.Open; } }

    public void Tick() {
        if (Connected) return;
        try { Connect(); } catch { Drop(); }
    }
    void Drop() { try { if (ws != null) ws.Abort(); } catch { } ws = null; pts.Clear(); }

    void Connect() {
        string f = Path.Combine(profile, "DevToolsActivePort");
        if (!File.Exists(f)) return;
        string port = File.ReadAllLines(f)[0].Trim();
        HttpWebRequest rq = (HttpWebRequest)WebRequest.Create("http://127.0.0.1:" + port + "/json/list");
        rq.Timeout = 1500;
        string json;
        using (WebResponse rs = rq.GetResponse()) using (StreamReader sr = new StreamReader(rs.GetResponseStream())) json = sr.ReadToEnd();
        Match m = Regex.Match(json, "\"url\":\\s*\"[^\"]*/panel/[^\"]*\"[^{}]*?\"webSocketDebuggerUrl\":\\s*\"([^\"]+)\"");
        if (!m.Success) return;
        ClientWebSocket c = new ClientWebSocket();
        CancellationTokenSource cts = new CancellationTokenSource(2500);
        c.ConnectAsync(new Uri(m.Groups[1].Value), cts.Token).Wait();
        ws = c;
        Thread t = new Thread(delegate() { Rx(c); }); t.IsBackground = true; t.Start();
        Send("{\"id\":1,\"method\":\"Runtime.evaluate\",\"params\":{\"expression\":\"window.devicePixelRatio\"}}");
    }
    void Rx(ClientWebSocket c) {
        byte[] buf = new byte[65536]; StringBuilder sb = new StringBuilder();
        try {
            while (c.State == WebSocketState.Open) {
                WebSocketReceiveResult r = c.ReceiveAsync(new ArraySegment<byte>(buf), CancellationToken.None).Result;
                if (r.MessageType == WebSocketMessageType.Close) break;
                sb.Append(Encoding.UTF8.GetString(buf, 0, r.Count));
                if (r.EndOfMessage) {
                    string t = sb.ToString(); sb.Length = 0;
                    if (gQueryId != 0 && t.StartsWith("{\"id\":" + gQueryId + ",")) gSwipeOk = t.Contains("\"value\":true") ? 1 : 0;
                    if (t.StartsWith("{\"id\":1,")) { Match mm = Regex.Match(t, "\"value\":([0-9.]+)"); if (mm.Success) dpr = double.Parse(mm.Groups[1].Value, CultureInfo.InvariantCulture); }
                }
            }
        } catch { }
    }
    // Los toques se envian desde su propio hilo, en orden: la ventana nunca espera a la red.
    void Send(string s) { if (!queue.TryAdd(s)) { string x; queue.TryTake(out x); queue.TryAdd(s); } }
    void SendLoop() {
        foreach (string s in queue.GetConsumingEnumerable()) {
            ClientWebSocket c = ws; if (c == null || c.State != WebSocketState.Open) continue;
            try { c.SendAsync(new ArraySegment<byte>(Encoding.UTF8.GetBytes(s)), WebSocketMessageType.Text, true, CancellationToken.None).Wait(1500); }
            catch { Drop(); }
        }
    }
    // Hora real del toque (segundos desde 1970), para que Edge calcule bien la velocidad del deslizamiento.
    static double Stamp(uint tickMs) {
        uint ago = unchecked((uint)Environment.TickCount - tickMs); if (ago > 1000) ago = 0;
        return (DateTime.UtcNow - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalSeconds - ago / 1000.0;
    }
    void Dispatch(string type, uint skip) {
        StringBuilder sb = new StringBuilder(); bool first = true;
        foreach (KeyValuePair<uint, PT> kv in pts) {
            if (kv.Key == skip) continue;
            if (!first) sb.Append(','); first = false;
            sb.Append("{\"x\":").Append(((kv.Value.X - Left) / dpr).ToString("0.##", CultureInfo.InvariantCulture))
              .Append(",\"y\":").Append(((kv.Value.Y - Top) / dpr).ToString("0.##", CultureInfo.InvariantCulture))
              .Append(",\"id\":").Append(kv.Key).Append('}');
        }
        if (lastTs <= 0) lastTs = Stamp((uint)Environment.TickCount);
        Send("{\"id\":" + (cmd++) + ",\"method\":\"Input.dispatchTouchEvent\",\"params\":{\"type\":\"" + type + "\",\"timestamp\":" + lastTs.ToString("0.000", CultureInfo.InvariantCulture) + ",\"touchPoints\":[" + sb + "]}}");
    }
    const string SwipeProbe = "(function(x,y){let e=document.elementFromPoint(x,y);for(;e;e=e.parentElement){if(e.id==='pager')return true;const cs=getComputedStyle(e);const ta=cs.touchAction;if(ta==='none'||ta==='pan-y')return false;if((cs.overflowX==='auto'||cs.overflowX==='scroll')&&e.scrollWidth>e.clientWidth+1)return false;}return false;})";
    void GestureBegin(PT p, uint tick) {
        gAct = true; gx = p.X; gy = p.Y; gLastX = p.X; gt = tick; gState = 0; gSwipeOk = -1;
        gQueryId = cmd++;
        string expr = SwipeProbe + "(" + ((p.X - Left) / dpr).ToString("0.#", CultureInfo.InvariantCulture) + "," + ((p.Y - Top) / dpr).ToString("0.#", CultureInfo.InvariantCulture) + ")";
        Send("{\"id\":" + gQueryId + ",\"method\":\"Runtime.evaluate\",\"params\":{\"expression\":\"" + expr.Replace("\\", "\\\\").Replace("\"", "\\\"") + "\",\"returnByValue\":true}}");
    }
    // true si este movimiento ya no se le pasa a la pagina (el deslizamiento de lado lo gestiona la capa)
    bool GestureMove(PT p) {
        if (!gAct) return false;
        gLastX = p.X;
        if (gState == 0) {
            int dx = p.X - gx, dy = p.Y - gy;
            if (Math.Abs(dx) > 12 || Math.Abs(dy) > 12) {
                if (gSwipeOk == 0) gState = 2;
                else if (gSwipeOk == 1) {
                    if (Math.Abs(dx) > 1.2 * Math.Abs(dy)) {
                        gState = 1;
                        Send("{\"id\":" + (cmd++) + ",\"method\":\"Input.dispatchTouchEvent\",\"params\":{\"type\":\"touchCancel\",\"touchPoints\":[]}}");
                    } else gState = 2;
                }
            }
        }
        return gState == 1;
    }
    void GestureFinish() {
        int dx = gLastX - gx; uint dt = unchecked((uint)Environment.TickCount - gt); if (dt < 1) dt = 1;
        if (Math.Abs(dx) >= 40 || (Math.Abs(dx) >= 14 && Math.Abs(dx) / (double)dt > 0.35)) {
            string key = dx < 0 ? "ArrowRight" : "ArrowLeft"; int vk = dx < 0 ? 39 : 37;
            Send("{\"id\":" + (cmd++) + ",\"method\":\"Input.dispatchKeyEvent\",\"params\":{\"type\":\"rawKeyDown\",\"key\":\"" + key + "\",\"code\":\"" + key + "\",\"windowsVirtualKeyCode\":" + vk + "}}");
            Send("{\"id\":" + (cmd++) + ",\"method\":\"Input.dispatchKeyEvent\",\"params\":{\"type\":\"keyUp\",\"key\":\"" + key + "\",\"code\":\"" + key + "\",\"windowsVirtualKeyCode\":" + vk + "}}");
        }
    }
    void End(uint id, bool up) {
        if (!pts.ContainsKey(id)) return;
        if (gState == 1 && pts.Count == 1) { pts.Remove(id); if (up) GestureFinish(); gAct = false; gState = 0; return; }
        gAct = false; gState = 0;
        if (pts.Count > 1) { Dispatch("touchMove", id); pts.Remove(id); }
        else { pts.Remove(id); Send("{\"id\":" + (cmd++) + ",\"method\":\"Input.dispatchTouchEvent\",\"params\":{\"type\":\"touchEnd\",\"timestamp\":" + lastTs.ToString("0.000", CultureInfo.InvariantCulture) + ",\"touchPoints\":[]}}"); }
    }

    protected override void WndProc(ref Message m) {
        int msg = m.Msg;
        if (msg == 0x21) { m.Result = new IntPtr(3); return; } // WM_MOUSEACTIVATE: nunca activar
        if (msg == 0x245 || msg == 0x246 || msg == 0x247 || msg == 0x24C) {
            uint id = (uint)((long)m.WParam & 0xFFFF);
            int type;
            if (GetPointerType(id, out type) && type == 2) { // PT_TOUCH
                if (msg == 0x24C || msg == 0x247) End(id, msg == 0x247);
                else {
                    PINFO pi;
                    if (GetPointerInfo(id, out pi)) {
                        bool known = pts.ContainsKey(id);
                        lastTs = Stamp(pi.time);
                        if (!known && !multi && pts.Count > 0) { m.Result = IntPtr.Zero; return; } // un solo dedo: los demas se ignoran
                        if (msg == 0x246) {
                            pts[id] = pi.px;
                            if (pts.Count == 1) GestureBegin(pi.px, Environment.TickCount > 0 ? (uint)Environment.TickCount : 0);
                            Dispatch("touchStart", uint.MaxValue);
                        } else if (known) {
                            pts[id] = pi.px;
                            if (!(pts.Count == 1 && GestureMove(pi.px))) Dispatch("touchMove", uint.MaxValue);
                        }
                    }
                }
                m.Result = IntPtr.Zero; return; // sin DefWindowProc: Windows no lo convierte en raton
            }
        }
        base.WndProc(ref m);
    }
}
'@
    [void][PbWin]::SetProcessDPIAware()
    $form = New-Object TouchOverlay($profile, [bool]$MultiTouch)
    $form.Show()
    $n = 0
    while ($true) {
        [Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 4
        $n++
        if ($n % 125 -eq 0) {    # cada ~0,5 s
            try {
                $t = Resolve-Target
                if ($t) { $b = $t.Bounds; $form.Place($b.X, $b.Y, $b.Width, $b.Height); $form.Tick() }
            } catch { }
        }
    }
}

if ($Shortcut) {
    $t = Resolve-Target
    if (-not $t) { throw 'Conecta el monitor y elige cual con -Monitor N o -Display (ver -List).' }
    if (-not $PSCommandPath) { throw 'Guarda el script en un archivo y ejecutalo desde ahi.' }
    New-Item -ItemType Directory -Force $dir | Out-Null
    $copy = Join-Path $dir 'abrir-panel-monitor.ps1'
    if ((Resolve-Path $PSCommandPath).Path -ne $copy) { Copy-Item $PSCommandPath $copy -Force }
    [pscustomobject]@{ display = $t.DeviceName; device = $Device; port = $Port } | ConvertTo-Json | Set-Content $cfgFile -Encoding UTF8
    $lnkPath = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Modo tactil PhoneBox.lnk'
    $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut($lnkPath)
    $lnk.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $lnk.Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$copy`" -Toggle"
    $lnk.WorkingDirectory = $dir
    $lnk.WindowStyle = 7
    $lnk.Description = 'Enciende o apaga el modo tactil de PhoneBox'
    $lnk.IconLocation = 'shell32.dll,22'
    $lnk.Save()
    Write-Host "Acceso creado en el escritorio: $lnkPath (un clic enciende el modo tactil, otro lo apaga)"
    return
}

if ($DryRun) {
    $t = Resolve-Target
    if ($t) { Write-Host "Monitor elegido: $($t.DeviceName) $($t.Bounds.Width)x$($t.Bounds.Height) en ($($t.Bounds.X),$($t.Bounds.Y))"; Write-Host "Abriria: `"$browser`" $((Get-EdgeArgs $t.Bounds) -join ' ')" }
    else { Write-Host 'El monitor elegido no esta conectado ahora.' }
    if ($Install) { Write-Host "Crearia $link con -Supervise -Display $(if ($t) { $t.DeviceName } else { '(el elegido)' })" }
    return
}

# Arranque normal desde la consola: dejar un vigilante escondido y salir.
if (-not $Supervise) {
    $t = Resolve-Target
    if ($Install) {
        if (-not $t) { throw 'Conecta el monitor y vuelve a ejecutar con -Install (el monitor elegido no esta conectado).' }
        if (-not $PSCommandPath) { throw 'Guarda el script en un archivo y ejecutalo desde ahi para usar -Install.' }
        New-Item -ItemType Directory -Force $dir | Out-Null
        $copy = Join-Path $dir 'abrir-panel-monitor.ps1'
        if ((Resolve-Path $PSCommandPath).Path -ne $copy) { Copy-Item $PSCommandPath $copy -Force }
        $script = $copy
        $Display = $t.DeviceName
    } else { $script = $PSCommandPath }
    if (-not $t) { Write-Host 'El monitor elegido no esta conectado; el vigilante esperara a que lo este.' }
    $argLine = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$script`" -Supervise -Device $Device -Port $Port" +
        $(if ($Display) { " -Display `"$Display`"" } elseif ($Monitor -ge 0) { " -Monitor $Monitor" } else { '' }) +
        $(if ($AllowMouse) { ' -AllowMouse' } else { '' }) + $(if ($MultiTouch) { ' -MultiTouch' } else { '' })
    if ($Install) {
        $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut($link)
        $lnk.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $lnk.Arguments = $argLine
        $lnk.WorkingDirectory = $dir
        $lnk.WindowStyle = 7
        $lnk.Description = 'Panel de PhoneBox en el monitor'
        $lnk.Save()
        Write-Host "Arranque automatico creado: $link"
    }
    if ($t) { New-Item -ItemType Directory -Force $dir | Out-Null; [pscustomobject]@{ display = $t.DeviceName; device = $Device; port = $Port } | ConvertTo-Json | Set-Content $cfgFile -Encoding UTF8 }
    $old = Get-PanelProcesses
    foreach ($w in $old.Watchers) { Stop-Process -Id $w.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -ArgumentList $argLine -WindowStyle Hidden
    Write-Host "Panel en marcha en $(if ($t) { $t.DeviceName } else { 'el monitor elegido' }). Para cerrarlo: -Stop"
    return
}

# ---- Vigilante (escondido) ----
$mutex = New-Object Threading.Mutex($false, "Local\PhoneBoxPanel-$Device")
if (-not $mutex.WaitOne(0)) { return }
New-Item -ItemType Directory -Force $profile | Out-Null
$lastStart = [datetime]::MinValue
$tick = 0
while ($true) {
    try {
        $t = Resolve-Target
        # el raton no entra al monitor tactil: ahi solo va el toque (cada medio segundo; un juego que limite el raton a su ventana manda)
        if ($t -and -not $AllowMouse) {
            $others = @([Windows.Forms.Screen]::AllScreens | Where-Object { $_.DeviceName -ne $t.DeviceName })
            if ($others.Count -gt 0) {
                $l = ($others | ForEach-Object { $_.Bounds.Left } | Measure-Object -Minimum).Minimum
                $tp = ($others | ForEach-Object { $_.Bounds.Top } | Measure-Object -Minimum).Minimum
                $r = ($others | ForEach-Object { $_.Bounds.Right } | Measure-Object -Maximum).Maximum
                $bt = ($others | ForEach-Object { $_.Bounds.Bottom } | Measure-Object -Maximum).Maximum
                $tb = $t.Bounds
                $overlap = ($tb.Left -lt $r) -and ($tb.Right -gt $l) -and ($tb.Top -lt $bt) -and ($tb.Bottom -gt $tp)
                $v = [Windows.Forms.SystemInformation]::VirtualScreen
                if (-not $overlap) { [PbWin]::KeepMouseIn($l, $tp, $r, $bt, $v.Left, $v.Top, $v.Right, $v.Bottom) }
            }
        }
        if ($tick % 6 -eq 0 -and $t) {
            $b = $t.Bounds
            if (-not (Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -and $_.CommandLine -match 'abrir-panel-monitor' -and $_.CommandLine -match '-Overlay' })) {
                Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -WindowStyle Hidden -ArgumentList ('-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -Overlay -Device ' + $Device + ' -Port ' + $Port + ' -Display "' + $t.DeviceName + '"' + $(if ($MultiTouch) { ' -MultiTouch' } else { '' }))
            }
            $edge = @(Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($profile) })
            if ($edge.Count -eq 0) {
                # el programa tiene que estar escuchando; si no, esperar (y no reintentar mas de una vez cada 10 s)
                $up = $false
                try { $c = New-Object Net.Sockets.TcpClient; $c.Connect('127.0.0.1', $Port); $c.Close(); $up = $true } catch { }
                if ($up -and ((Get-Date) - $lastStart).TotalSeconds -gt 10) {
                    Start-Process -FilePath $browser -ArgumentList (Get-EdgeArgs $b)
                    $lastStart = Get-Date
                }
            } else {
                $h = [PbWin]::Find([uint32[]]@($edge | ForEach-Object { [uint32]$_.ProcessId }))
                if ($h -ne [IntPtr]::Zero -and [PbWin]::NeedsPin($h, $b.X, $b.Y, $b.Width, $b.Height)) { [PbWin]::Pin($h, $b.X, $b.Y, $b.Width, $b.Height) }
            }
        }
    } catch { }
    $tick++
    Start-Sleep -Milliseconds 500
}
