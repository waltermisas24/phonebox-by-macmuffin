<#
.SYNOPSIS
  Compila el visor del panel (PhoneBoxPanel.exe) y lo instala en %LOCALAPPDATA%\PhoneBox\panel-host.
  Necesita el SDK de .NET y el entorno WebView2 (viene con Edge). Despues, abrir-panel-monitor.ps1 lo usa solo.
  Para volver a Edge: .\instalar.ps1 -Quitar
#>
param([switch]$Quitar)
$ErrorActionPreference = 'Stop'
$dest = Join-Path $env:LOCALAPPDATA 'PhoneBox\panel-host'
if ($Quitar) { Remove-Item $dest -Recurse -Force -ErrorAction SilentlyContinue; Write-Host 'Visor quitado: el panel se abrira con Edge.'; return }
Get-Process PhoneBoxPanel -ErrorAction SilentlyContinue | Stop-Process -Force
dotnet publish (Join-Path $PSScriptRoot 'PhoneBoxPanel.csproj') -c Release -r win-x64 --self-contained false -o $dest | Out-Host
Write-Host "Visor instalado en $dest"
