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
    .\abrir-panel-monitor.ps1 -Uninstall            quita el arranque automatico

.PARAMETER Monitor
  Numero del monitor segun -List. Por defecto, el primero que no sea el principal.
.PARAMETER Display
  Nombre del monitor segun -List (por ejemplo \\.\DISPLAY3). Con -Install se guarda este nombre, que es mas estable que el numero.
.PARAMETER AllowMouse
  Deja que el raton tambien entre al monitor tactil (por defecto no entra: ahi solo va el toque).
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
    $watch = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -match 'abrir-panel-monitor' -and $_.CommandLine -match '-Supervise' })
    [pscustomobject]@{ Edge = $edge; Watchers = $watch }
}

if ($Stop) {
    $p = Get-PanelProcesses
    foreach ($w in $p.Watchers) { Stop-Process -Id $w.ProcessId -Force -ErrorAction SilentlyContinue }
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
      '--disable-features=Translate', '--noerrdialogs', '--disable-session-crashed-bubble')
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
        $(if ($AllowMouse) { ' -AllowMouse' } else { '' })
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
