<#
.SYNOPSIS
  Deja LibreHardwareMonitor abriendose solo al iniciar sesion, como administrador y con su servidor web activo, para que PhoneBox
  muestre la temperatura del procesador.

.DESCRIPTION
  PhoneBox lee la temperatura y el consumo de la CPU de LibreHardwareMonitor (http://127.0.0.1:8085/data.json). Para leer
  los sensores necesita permisos de administrador, asi que se registra una tarea programada "LibreHardwareMonitor (PhoneBox)"
  que lo abre al iniciar sesion con esos permisos, minimizado, y se arranca ahora. Pide el permiso de Windows una vez.
  Instalalo antes con:  winget install LibreHardwareMonitor.LibreHardwareMonitor

    .\arrancar-lhm-como-administrador.ps1           crea y arranca la tarea
    .\arrancar-lhm-como-administrador.ps1 -Quitar   la borra
.PARAMETER Exe
  Ruta de LibreHardwareMonitor.exe. Por defecto la que deja winget.
#>
param(
    [string]$Exe = (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages\LibreHardwareMonitor.LibreHardwareMonitor_Microsoft.Winget.Source_8wekyb3d8bbwe\LibreHardwareMonitor.exe'),
    [switch]$Quitar
)
$ErrorActionPreference = 'Stop'
$name = 'LibreHardwareMonitor (PhoneBox)'
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    $argsList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Exe', "`"$Exe`"")
    if ($Quitar) { $argsList += '-Quitar' }
    Start-Process powershell -Verb RunAs -ArgumentList $argsList -Wait
    return
}
if ($Quitar) {
    Unregister-ScheduledTask -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host "Tarea '$name' eliminada."
    return
}
if (-not (Test-Path $Exe)) { throw "No encuentro $Exe (instala LibreHardwareMonitor con winget)." }
$user = "$env:USERDOMAIN\$env:USERNAME"
$action = New-ScheduledTaskAction -Execute $Exe -WorkingDirectory (Split-Path $Exe)
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName $name -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
if (-not (Get-Process LibreHardwareMonitor -ErrorAction SilentlyContinue)) { Start-ScheduledTask -TaskName $name }
Write-Host "Listo: LibreHardwareMonitor se abre como administrador al iniciar sesion."
