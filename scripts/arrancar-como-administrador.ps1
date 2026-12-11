<#
.SYNOPSIS
  Hace que PhoneBox arranque como administrador al iniciar sesion, para ver la red de cada programa (pagina Procesos > RED).

.DESCRIPTION
  Windows solo deja medir la red por programa a un proceso con permisos de administrador. Este script crea una tarea programada
  "PhoneBox (administrador)" que abre el agente al iniciar sesion con esos permisos (sin pedir confirmacion cada vez), la
  arranca y quita el acceso de Inicio normal de PhoneBox para que no se abra dos veces. Pide el permiso de Windows una vez.

  Efecto a tener en cuenta: todo lo que el agente abre (atajos del panel, programas reiniciados desde Procesos) tambien se abre
  como administrador.

    .\arrancar-como-administrador.ps1 -Port 8766     crea y arranca la tarea
    .\arrancar-como-administrador.ps1 -Quitar        la borra (y deja el acceso normal de Inicio)
.PARAMETER Port
  Puerto del agente (--port). Por defecto 8765.
.PARAMETER Exe
  Ruta de PhoneBoxAgent.exe. Por defecto la instalada en %LOCALAPPDATA%\PhoneBox\app.
#>
param(
    [int]$Port = 8765,
    [string]$Exe = "$env:LOCALAPPDATA\PhoneBox\app\PhoneBoxAgent.exe",
    [switch]$Quitar
)
$ErrorActionPreference = 'Stop'
$name = 'PhoneBox (administrador)'
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    # se vuelve a lanzar a si mismo con permisos (Windows muestra su ventana de confirmacion)
    $argsList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Port', $Port, '-Exe', "`"$Exe`"")
    if ($Quitar) { $argsList += '-Quitar' }
    Start-Process powershell -Verb RunAs -ArgumentList $argsList -Wait
    return
}
if ($Quitar) {
    Unregister-ScheduledTask -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host "Tarea '$name' eliminada."
    return
}
if (-not (Test-Path $Exe)) { throw "No encuentro $Exe" }
$user = "$env:USERDOMAIN\$env:USERNAME"
$action = New-ScheduledTaskAction -Execute $Exe -Argument "--port $Port" -WorkingDirectory (Split-Path $Exe)
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName $name -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
# el acceso normal de Inicio abriria una segunda copia sin permisos
$startup = [Environment]::GetFolderPath('Startup')
$sh = New-Object -ComObject WScript.Shell
Get-ChildItem $startup -Filter *.lnk | Where-Object { $sh.CreateShortcut($_.FullName).TargetPath -like '*PhoneBoxAgent.exe' } | ForEach-Object { Remove-Item $_.FullName; Write-Host "Quitado el acceso de Inicio: $($_.Name)" }
# cierra el agente que este abierto sin permisos y arranca el de la tarea
Get-Process PhoneBoxAgent -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep 3
Start-ScheduledTask -TaskName $name
Write-Host "Listo: PhoneBox se abre como administrador al iniciar sesion."
