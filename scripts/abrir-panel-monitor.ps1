<#
.SYNOPSIS
  Abre el panel de PhoneBox en pantalla completa en un monitor concreto (por ejemplo un monitor portatil tactil).

.DESCRIPTION
  El panel es una pagina del propio programa (http://127.0.0.1:8765/panel/). Este script la abre con Edge (o Chrome) en su
  propia ventana de aplicacion, la lleva al monitor elegido y la pone a pantalla completa. Usa un perfil de navegador
  aparte, asi que no toca tu Edge normal. No necesita administrador ni instalar nada.

    .\abrir-panel-monitor.ps1 -List                 muestra los monitores y su numero
    .\abrir-panel-monitor.ps1 -Monitor 1            abre el panel en el monitor 1
    .\abrir-panel-monitor.ps1 -Monitor 1 -Install   ademas lo deja abriendose solo al iniciar sesion en Windows
    .\abrir-panel-monitor.ps1 -Uninstall            quita el arranque automatico

.PARAMETER Monitor
  Numero del monitor segun -List (0 es el primero de la lista). Por defecto, el primero que no sea el principal.
.PARAMETER Windowed
  Sin pantalla completa (ventana normal en ese monitor).
.PARAMETER Install
  Crea el acceso de arranque en la carpeta Inicio y copia este script a %LOCALAPPDATA%\PhoneBox.
.PARAMETER Aislar
  Aisla ese monitor del escritorio normal: el cursor del raton no puede entrar en el, y la ventana no sale en Alt+Tab ni
  en la barra de tareas. El script se queda en segundo plano vigilando hasta que se cierra la ventana del panel.
  Salida de emergencia: mantener pulsado Ctrl+Alt+Mayus libera el raton mientras lo tengas pulsado.
.PARAMETER Port
  Puerto de PhoneBox. Por defecto (0) se detecta solo: PhoneBox cambia de puerto si el 8765 esta ocupado por otro programa.
.PARAMETER Device
  Nombre del dispositivo en PhoneBox (Ajustes > Telefonos): tiene sus propias paginas. Letras y numeros.
.PARAMETER DryRun
  Solo muestra lo que haria.
#>
param(
    [switch]$List,
    [int]$Monitor = -1,
    [switch]$Windowed,
    [switch]$Install,
    [switch]$Aislar,
    [switch]$Uninstall,
    [switch]$DryRun,
    [string]$Device = 'monitor',
    [int]$Port = 0
)
$ErrorActionPreference = 'Stop'
if ($Device -notmatch '^[A-Za-z0-9]{1,32}$') { throw 'Device: solo letras y numeros, hasta 32.' }

Add-Type -AssemblyName System.Windows.Forms
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class PbWin {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hgt, uint flags);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vk);
    [DllImport("user32.dll", EntryPoint = "GetWindowLong")] public static extern int GetExStyle(IntPtr h, int idx);
    [DllImport("user32.dll", EntryPoint = "SetWindowLong")] public static extern int SetExStyle(IntPtr h, int idx, int val);
    [StructLayout(LayoutKind.Sequential)] public struct PT { public int X; public int Y; }
    [DllImport("user32.dll", EntryPoint = "GetCursorPos")] public static extern bool GetPt(out PT p);
    [StructLayout(LayoutKind.Sequential)] public struct PbRect { public int Left; public int Top; public int Right; public int Bottom; }
    [DllImport("user32.dll", EntryPoint = "ClipCursor")] public static extern bool ClipTo(ref PbRect r);
    [DllImport("user32.dll", EntryPoint = "ClipCursor")] public static extern bool ClipFree(IntPtr none);
    [DllImport("user32.dll")] public static extern bool GetClipCursor(out PbRect r);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
}
'@
[void][PbWin]::SetProcessDPIAware()   # coordenadas en pixeles reales, tambien con monitores a distinta escala

$screens = @([Windows.Forms.Screen]::AllScreens)
if ($List) {
    for ($i = 0; $i -lt $screens.Count; $i++) {
        $s = $screens[$i]
        '{0}: {1}x{2} en ({3},{4}){5}' -f $i, $s.Bounds.Width, $s.Bounds.Height, $s.Bounds.X, $s.Bounds.Y, $(if ($s.Primary) { '  [principal]' } else { '' })
    }
    return
}

$dir = Join-Path $env:LOCALAPPDATA 'PhoneBox'
$startup = [Environment]::GetFolderPath('Startup')
$link = Join-Path $startup 'PhoneBox panel.lnk'

if ($Uninstall) {
    Remove-Item $link -ErrorAction SilentlyContinue
    Write-Host 'Arranque automatico del panel quitado.'
    return
}

if ($Monitor -lt 0) {
    $Monitor = 0
    for ($i = 0; $i -lt $screens.Count; $i++) { if (-not $screens[$i].Primary) { $Monitor = $i; break } }
}

if ($Install) {
    if (-not $PSCommandPath) { throw 'Guarda el script en un archivo y ejecutalo desde ahi para usar -Install.' }
    New-Item -ItemType Directory -Force $dir | Out-Null
    $copy = Join-Path $dir 'abrir-panel-monitor.ps1'
    if ((Resolve-Path $PSCommandPath).Path -ne $copy) { Copy-Item $PSCommandPath $copy -Force }
    $args2 = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$copy`" -Monitor $Monitor -Device $Device" + $(if ($Port -gt 0) { " -Port $Port" } else { '' }) + $(if ($Windowed) { ' -Windowed' } else { '' }) + $(if ($Aislar) { ' -Aislar' } else { '' })
    if ($DryRun) { Write-Host "Crearia $link -> powershell.exe $args2"; return }
    $shell = New-Object -ComObject WScript.Shell
    $lnk = $shell.CreateShortcut($link)
    $lnk.TargetPath = (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe')
    $lnk.Arguments = $args2
    $lnk.WorkingDirectory = $dir
    $lnk.WindowStyle = 7
    $lnk.Description = 'Panel de PhoneBox en el monitor'
    $lnk.Save()
    Write-Host "Arranque automatico creado: $link"
}

# el visor propio (tools/panel-host, se instala con instalar.ps1): una ventana que nunca toma el foco, para que un toque
# en el panel no saque de un juego a pantalla completa. Si no esta, se usa el navegador (Edge viene con Windows 10/11).
$hostExe = Join-Path $dir 'panel-host\PhoneBoxPanel.exe'
$useHost = (Test-Path $hostExe) -and -not $Windowed
# el navegador: Edge viene con Windows 10/11; Chrome si no hay Edge
$browser = @(
    "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
    "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $browser -and -not $useHost) { throw 'No encontre Microsoft Edge ni Google Chrome.' }

# si el monitor no esta conectado (por ejemplo al iniciar sesion), esperar un poco y, si no aparece, no abrir nada
$deadline = (Get-Date).AddSeconds($(if ($Install -or $DryRun) { 0 } else { 60 }))
while ($Monitor -ge @([Windows.Forms.Screen]::AllScreens).Count -and (Get-Date) -lt $deadline) { Start-Sleep -Seconds 3 }
$screens = @([Windows.Forms.Screen]::AllScreens)
if ($Monitor -ge $screens.Count) {
    if ($DryRun -or $Install) { Write-Host "El monitor $Monitor no esta conectado ahora; el panel se abrira cuando lo este al iniciar sesion." }
    else { Write-Host "El monitor $Monitor no esta conectado: no se abre el panel." }
    if (-not $Install) { return }
}
if ($Monitor -lt $screens.Count) { $target = $screens[$Monitor].Bounds }

# puerto de PhoneBox: el de -Port, o el primero que escuche el proceso PhoneBoxAgent y sirva /panel/
$fixedPort = $Port
function Find-PhoneBoxPort {
    if ($fixedPort -gt 0) { return $fixedPort }
    $ids = @(Get-Process -Name 'PhoneBoxAgent' -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
    if (-not $ids) { return 0 }
    $ports = @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Where-Object { $ids -contains $_.OwningProcess -and $_.LocalAddress -in '127.0.0.1', '0.0.0.0', '::' } | ForEach-Object { $_.LocalPort } | Sort-Object -Unique)
    foreach ($pt in $ports) {
        try { if ((Invoke-WebRequest "http://127.0.0.1:$pt/panel/" -UseBasicParsing -TimeoutSec 3).StatusCode -eq 200) { return $pt } } catch { }
    }
    return 0
}
$found = Find-PhoneBoxPort
$Port = if ($found -gt 0) { $found } else { 8765 }
$url = "http://127.0.0.1:$Port/panel/?device=$Device"
$profile = Join-Path $dir 'panel-perfil'
$x = if ($target) { $target.X + 60 } else { 0 }
$y = if ($target) { $target.Y + 60 } else { 0 }
$flags = @("--app=$url", "--user-data-dir=`"$profile`"", "--window-position=$x,$y", '--window-size=900,500',
    '--overscroll-history-navigation=0', '--disable-pinch', '--no-first-run', '--no-default-browser-check', '--disable-features=Translate')
if ($DryRun -and $useHost) { Write-Host "Abriria el visor: `"$hostExe`" --url $url --monitor $Monitor" }
if ($DryRun) { if (-not $useHost) { Write-Host "Abriria: `"$browser`" $($flags -join ' ')" }; if ($target) { Write-Host "En el monitor ${Monitor}: $($target.Width)x$($target.Height) en ($($target.X),$($target.Y)) $(if (-not $Windowed) { '+ pantalla completa' })" }; return }
if ($Install -and -not $target) { return }

# esperar al programa (el panel no carga sin el)
$until = (Get-Date).AddSeconds(90)
while ($found -le 0) {
    if ((Get-Date) -gt $until) { throw 'PhoneBox no responde. Abrelo desde el menu Inicio y repite.' }
    Start-Sleep -Seconds 2
    $found = Find-PhoneBoxPort
}
$Port = $found
$url = "http://127.0.0.1:$Port/panel/?device=$Device"
$flags[0] = "--app=$url"
Write-Host "PhoneBox en el puerto $Port."

if ($useHost) {
    $p = Start-Process -FilePath $hostExe -ArgumentList '--url', $url, '--monitor', $Monitor -PassThru
    $hwnd = [IntPtr]::Zero
    # es una ventana de herramientas: Windows no la da como ventana principal del proceso, se busca por su titulo
    # ([NullString]::Value y no $null: PowerShell pasaria $null como texto vacio)
    for ($n = 0; $n -lt 60 -and $hwnd -eq [IntPtr]::Zero; $n++) { Start-Sleep -Milliseconds 500; $hwnd = [PbWin]::FindWindow([NullString]::Value, 'PhoneBox panel') }
    if ($hwnd -eq [IntPtr]::Zero) { Write-Host 'La ventana no aparecio a tiempo.'; return }
} else {
    New-Item -ItemType Directory -Force $profile | Out-Null
    $p = Start-Process -FilePath $browser -ArgumentList $flags -PassThru
    # la ventana de la aplicacion: la del proceso que usa nuestro perfil
    $hwnd = [IntPtr]::Zero
    for ($n = 0; $n -lt 60 -and $hwnd -eq [IntPtr]::Zero; $n++) {
        Start-Sleep -Milliseconds 500
        foreach ($proc in Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($browser)) -ErrorAction SilentlyContinue) {
            if ($proc.MainWindowHandle -ne [IntPtr]::Zero -and $proc.MainWindowTitle) {
                $cmd = (Get-CimInstance Win32_Process -Filter "ProcessId=$($proc.Id)" -ErrorAction SilentlyContinue).CommandLine
                if ($cmd -and $cmd.Contains($profile)) { $hwnd = $proc.MainWindowHandle; break }
            }
        }
    }
    if ($hwnd -eq [IntPtr]::Zero) { Write-Host 'La ventana no aparecio a tiempo.'; return }
    # al monitor elegido (pixeles reales), cubriendolo entero
    [void][PbWin]::ShowWindow($hwnd, 9)
    [void][PbWin]::SetWindowPos($hwnd, [IntPtr]::Zero, $target.X, $target.Y, $target.Width, $target.Height, 0x0040)
    if (-not $Windowed) {
        [void][PbWin]::SetForegroundWindow($hwnd)
        Start-Sleep -Milliseconds 400
        [PbWin]::keybd_event(0x7A, 0, 0, [UIntPtr]::Zero)    # F11: pantalla completa
        [PbWin]::keybd_event(0x7A, 0, 2, [UIntPtr]::Zero)
    }
}
Write-Host "Panel abierto en el monitor $Monitor."

if ($Aislar) {
    if (-not $useHost) {
        Start-Sleep -Milliseconds 800   # que termine la pantalla completa antes de tocar los estilos
        # fuera de Alt+Tab y de la barra de tareas: ventana de herramientas, sin boton de aplicacion y sin tomar el foco
        $ex = [PbWin]::GetExStyle($hwnd, -20)
        $ex = ($ex -bor 0x00000080 -bor 0x08000000) -band (-bnot 0x00040000)
        [void][PbWin]::ShowWindow($hwnd, 0)
        [void][PbWin]::SetExStyle($hwnd, -20, $ex)
        [void][PbWin]::ShowWindow($hwnd, 4)
        [void][PbWin]::SetWindowPos($hwnd, [IntPtr]::Zero, $target.X, $target.Y, $target.Width, $target.Height, 0x0054)
    }

    # zonas por las que SI puede andar el raton: el resto de monitores
    $others = @([Windows.Forms.Screen]::AllScreens | Where-Object { $_.Bounds -ne $target } | ForEach-Object { $_.Bounds })
    if ($others.Count -eq 0) { Write-Host 'No hay otro monitor: no se puede aislar el raton.'; return }
    $box = [Drawing.Rectangle]::FromLTRB(($others | ForEach-Object { $_.Left } | Measure-Object -Minimum).Minimum, ($others | ForEach-Object { $_.Top } | Measure-Object -Minimum).Minimum,
        ($others | ForEach-Object { $_.Right } | Measure-Object -Maximum).Maximum, ($others | ForEach-Object { $_.Bottom } | Measure-Object -Maximum).Maximum)
    # Si el monitor del panel no queda dentro de esa zona, se encierra el cursor en ella (ClipCursor): al llegar al borde
    # simplemente se para, sin rebotes, y un toque en la pantalla tampoco puede arrastrarlo alli. Si el monitor queda en
    # medio de los otros, no se puede encerrar y se devuelve el cursor a donde estaba.
    $clip = -not $box.IntersectsWith($target)
    $rc = New-Object PbWin+PbRect
    $rc.Left = $box.Left; $rc.Top = $box.Top; $rc.Right = $box.Right; $rc.Bottom = $box.Bottom

    Write-Host "Aislamiento activo ($(if ($clip) { 'cursor encerrado' } else { 'cursor devuelto' })). Mantener Ctrl+Alt+Mayus libera el raton."
    $pt = New-Object PbWin+PT
    $last = $null; $tick = 0
    try {
        while ([PbWin]::IsWindow($hwnd)) {
            Start-Sleep -Milliseconds 20
            # salida de emergencia: Ctrl + Alt + Mayus pulsados a la vez
            if (([PbWin]::GetAsyncKeyState(0x11) -band 0x8000) -and ([PbWin]::GetAsyncKeyState(0x12) -band 0x8000) -and ([PbWin]::GetAsyncKeyState(0x10) -band 0x8000)) {
                [void][PbWin]::ClipFree([IntPtr]::Zero); continue
            }
            # algunos programas sueltan el encierro: cada ~100 ms se mira el que hay y solo se vuelve a poner si deja
            # entrar en el monitor del panel (sin encierro, Windows da todo el escritorio). Un juego que encierra el
            # cursor en su ventana, dentro de la zona permitida, se respeta.
            if ($clip -and ($tick++ % 5 -eq 0)) {
                $cur = New-Object PbWin+PbRect
                if (-not [PbWin]::GetClipCursor([ref]$cur) -or [Drawing.Rectangle]::FromLTRB($cur.Left, $cur.Top, $cur.Right, $cur.Bottom).IntersectsWith($target)) { [void][PbWin]::ClipTo([ref]$rc) }
            }
            [void][PbWin]::GetPt([ref]$pt)
            if (-not $target.Contains($pt.X, $pt.Y)) {
                # un toque en el panel manda el cursor al punto tocado y el encierro lo deja en un borde: salto grande y
                # justo en el borde de la zona. Un raton no hace eso; se devuelve el cursor a donde estaba.
                if ($clip -and $last) {
                    $jump = [math]::Sqrt([math]::Pow($pt.X - $last[0], 2) + [math]::Pow($pt.Y - $last[1], 2))
                    $onEdge = ($pt.X -le $box.Left) -or ($pt.X -ge $box.Right - 1) -or ($pt.Y -le $box.Top) -or ($pt.Y -ge $box.Bottom - 1)
                    if ($jump -gt 250 -and $onEdge) { [void][PbWin]::SetCursorPos($last[0], $last[1]); continue }
                }
                $last = @($pt.X, $pt.Y); continue
            }
            # el cursor esta en el monitor del panel: volver al ultimo sitio donde estaba fuera (o al centro del primero)
            if ($last) { [void][PbWin]::SetCursorPos($last[0], $last[1]) }
            else { $o = $others[0]; [void][PbWin]::SetCursorPos($o.Left + [int]($o.Width / 2), $o.Top + [int]($o.Height / 2)) }
        }
    }
    finally { [void][PbWin]::ClipFree([IntPtr]::Zero) }
    Write-Host 'La ventana del panel se cerro: aislamiento terminado.'
}
