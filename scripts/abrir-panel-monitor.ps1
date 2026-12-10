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
    [switch]$Uninstall,
    [switch]$DryRun,
    [string]$Device = 'monitor',
    [int]$Port = 8765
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
    $args2 = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$copy`" -Monitor $Monitor -Device $Device -Port $Port" + $(if ($Windowed) { ' -Windowed' } else { '' })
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

# el navegador: Edge viene con Windows 10/11; Chrome si no hay Edge
$browser = @(
    "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
    "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $browser) { throw 'No encontre Microsoft Edge ni Google Chrome.' }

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

$url = "http://127.0.0.1:$Port/panel/?device=$Device"
$profile = Join-Path $dir 'panel-perfil'
$x = if ($target) { $target.X + 60 } else { 0 }
$y = if ($target) { $target.Y + 60 } else { 0 }
$flags = @("--app=$url", "--user-data-dir=`"$profile`"", "--window-position=$x,$y", '--window-size=900,500',
    '--overscroll-history-navigation=0', '--disable-pinch', '--no-first-run', '--no-default-browser-check', '--disable-features=Translate')
if ($DryRun) { Write-Host "Abriria: `"$browser`" $($flags -join ' ')"; if ($target) { Write-Host "En el monitor ${Monitor}: $($target.Width)x$($target.Height) en ($($target.X),$($target.Y)) $(if (-not $Windowed) { '+ pantalla completa' })" }; return }
if ($Install -and -not $target) { return }

# esperar al programa (el panel no carga sin el)
$until = (Get-Date).AddSeconds(90)
while ($true) {
    try { $c = New-Object Net.Sockets.TcpClient; $c.Connect('127.0.0.1', $Port); $c.Close(); break } catch { }
    if ((Get-Date) -gt $until) { throw "PhoneBox no responde en el puerto $Port. Abrelo desde el menu Inicio y repite." }
    Start-Sleep -Seconds 2
}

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
Write-Host "Panel abierto en el monitor $Monitor."
