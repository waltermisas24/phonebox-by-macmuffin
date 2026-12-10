<#
.SYNOPSIS
  Mide, mientras corre un juego, cuanta GPU y CPU usan el juego y el panel (modo escritorio), para ver por que el panel
  se siente lento. Guarda un CSV (una fila por segundo) y muestra un resumen al terminar. No cambia nada del sistema.

.DESCRIPTION
  Columnas: uso 3D de la GPU del juego y del panel (todos sus procesos de WebView2 y la ventana del panel), uso total de
  la GPU, reloj, temperatura, potencia y motivo de limitacion de la GPU (nvidia-smi), CPU de cada uno y el uso de la
  GPU en el momento. Etiqueta cada medicion con -Label (por ejemplo base, juego, juego-prioridad-normal).

    .\medir-rendimiento-panel.ps1 -Label juego -Game GhostOfTsushima -Seconds 120
    .\medir-rendimiento-panel.ps1 -Label base -Seconds 60            (sin juego: la linea de base)
#>
param(
    [string]$Label = 'medicion',
    [string]$Game = '',
    [int]$Seconds = 120,
    [string]$OutDir = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PhoneBox-respaldo\rendimiento')
)
$ErrorActionPreference = 'SilentlyContinue'
New-Item -ItemType Directory -Force $OutDir | Out-Null
$csv = Join-Path $OutDir ("{0:yyyyMMdd-HHmmss}-{1}.csv" -f (Get-Date), $Label)

function Get-PanelPids {
    $p = @()
    $p += Get-CimInstance Win32_Process -Filter "Name='msedgewebview2.exe'" | Where-Object { $_.CommandLine -match 'panel-webview' } | ForEach-Object { $_.ProcessId }
    $p += Get-CimInstance Win32_Process -Filter "Name='PhoneBoxAgent.exe'" | Where-Object { $_.CommandLine -match '--panel' } | ForEach-Object { $_.ProcessId }
    $p
}
$gamePids = @()
if ($Game) { $gamePids = @(Get-Process -Name $Game | ForEach-Object { $_.Id }) }
if ($Game -and $gamePids.Count -eq 0) { Write-Host "No encuentro el proceso '$Game'. Abre el juego primero."; return }
$nv = (Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue).Source

$rows = @()
$cpuPrev = @{}
Write-Host "Midiendo $Seconds s ($Label). Usa el panel como siempre: desliza de lado y arriba, toca widgets."
for ($i = 0; $i -lt $Seconds; $i++) {
    $t0 = Get-Date
    $panelPids = @(Get-PanelPids)
    $samples = (Get-Counter '\GPU Engine(*engtype_3D)\Utilization Percentage' -ErrorAction SilentlyContinue).CounterSamples
    $gpuGame = 0.0; $gpuPanel = 0.0; $gpuAll = 0.0
    foreach ($s in $samples) {
        if ($s.InstanceName -match 'pid_(\d+)_') {
            $id = [int]$Matches[1]; $v = $s.CookedValue; $gpuAll += $v
            if ($gamePids -contains $id) { $gpuGame += $v } elseif ($panelPids -contains $id) { $gpuPanel += $v }
        }
    }
    $cpu = @{ game = 0.0; panel = 0.0 }
    foreach ($kind in 'game', 'panel') {
        $ids = if ($kind -eq 'game') { $gamePids } else { $panelPids }
        foreach ($id in $ids) {
            $pr = Get-Process -Id $id -ErrorAction SilentlyContinue; if (-not $pr) { continue }
            $now = $pr.TotalProcessorTime.TotalSeconds
            if ($cpuPrev.ContainsKey($id)) { $cpu[$kind] += (($now - $cpuPrev[$id]) / 1.0) * 100 / [Environment]::ProcessorCount }
            $cpuPrev[$id] = $now
        }
    }
    $clock = ''; $temp = ''; $power = ''; $throttle = ''; $util = ''
    if ($nv) {
        $o = (& $nv --query-gpu=utilization.gpu,clocks.gr,temperature.gpu,power.draw,clocks_throttle_reasons.active --format=csv,noheader,nounits) -split ',\s*'
        if ($o.Count -ge 5) { $util = $o[0]; $clock = $o[1]; $temp = $o[2]; $power = $o[3]; $throttle = $o[4] }
    }
    $rows += [pscustomobject]@{
        t = $i; gpu_total_nvsmi = $util; gpu3d_all = [math]::Round($gpuAll, 1); gpu3d_game = [math]::Round($gpuGame, 1); gpu3d_panel = [math]::Round($gpuPanel, 1)
        cpu_game = [math]::Round($cpu.game, 1); cpu_panel = [math]::Round($cpu.panel, 1); gpu_clock_mhz = $clock; gpu_temp_c = $temp; gpu_power_w = $power; throttle = $throttle
    }
    $left = 1000 - ((Get-Date) - $t0).TotalMilliseconds
    if ($left -gt 0) { Start-Sleep -Milliseconds $left }
}
$rows | Export-Csv $csv -NoTypeInformation -Encoding UTF8

function Avg($name) { [math]::Round((($rows | Where-Object { $_.$name -ne '' } | ForEach-Object { [double]$_.$name } | Measure-Object -Average).Average), 1) }
function Max($name) { [math]::Round((($rows | Where-Object { $_.$name -ne '' } | ForEach-Object { [double]$_.$name } | Measure-Object -Maximum).Maximum), 1) }
Write-Host ''
Write-Host "Resumen ($Label, $Seconds s):"
Write-Host ("  GPU total (nvidia-smi): media {0} %  maximo {1} %" -f (Avg 'gpu_total_nvsmi'), (Max 'gpu_total_nvsmi'))
Write-Host ("  GPU 3D del juego:       media {0} %  maximo {1} %" -f (Avg 'gpu3d_game'), (Max 'gpu3d_game'))
Write-Host ("  GPU 3D del panel:       media {0} %  maximo {1} %" -f (Avg 'gpu3d_panel'), (Max 'gpu3d_panel'))
Write-Host ("  CPU del juego / panel:  media {0} % / {1} %  (de todo el procesador)" -f (Avg 'cpu_game'), (Avg 'cpu_panel'))
Write-Host ("  Reloj GPU: media {0} MHz   Temperatura: maximo {1} C   Potencia: media {2} W" -f (Avg 'gpu_clock_mhz'), (Max 'gpu_temp_c'), (Avg 'gpu_power_w'))
Write-Host "  CSV: $csv"
