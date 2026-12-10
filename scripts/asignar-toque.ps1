<#
.SYNOPSIS
  Asigna el toque de una pantalla tactil USB a su propio monitor (cuando Windows lo trata como una tableta grafica
  sobre el monitor principal y no existe la asignacion de "Configuracion de Tablet PC").

.DESCRIPTION
  Windows guarda a que monitor pertenece cada digitalizador tactil en
  HKLM\SOFTWARE\Microsoft\Wisp\Pen\Digimon. Este script cambia esa asignacion para que el digitalizador tactil
  indicado apunte al monitor indicado, guarda una copia de lo anterior y reinicia el dispositivo tactil.
  Pide permisos de administrador (aparece el aviso de Windows: hay que aceptarlo). Para deshacerlo: -Restore.

    .\asignar-toque.ps1 -Monitor T101G            asigna el toque al monitor T101G (nombre de -List)
    .\asignar-toque.ps1 -List                     muestra monitores y digitalizadores
    .\asignar-toque.ps1 -Restore                  vuelve a la asignacion guardada
    .\asignar-toque.ps1 -Monitor T101G -DryRun    solo muestra lo que cambiaria

  PhoneBox lo usa desde Ajustes (boton Reparar toque) con -TargetPath (la ruta del monitor) y -Auto (busca solo el
  digitalizador tactil y no espera una tecla al terminar).
#>
param(
    [string]$Monitor = '',
    [string]$Digitizer = '',
    [string]$TargetPath = '',
    [switch]$Auto,
    [switch]$List,
    [switch]$Restore,
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
$key = 'HKLM:\SOFTWARE\Microsoft\Wisp\Pen\Digimon'
function Get-TouchVids {
    # los digitalizadores tactiles presentes: HID\VID_xxxx&PID_xxxx con 'tactil' o 'touch' en su nombre
    @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -like 'HID\VID_*' -and $_.FriendlyName -match 't.ctil|touch' } |
        ForEach-Object { ($_.InstanceId -split '\\')[1] -replace '&MI_.*$', '' } | Sort-Object -Unique)
}
$backup = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PhoneBox-respaldo\toque-asignacion-anterior.json'

function Get-Mapping {
    $p = Get-ItemProperty $key -ErrorAction SilentlyContinue
    if (-not $p) { return @() }
    $p.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' } | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Value = [string]$_.Value } }
}

if ($List) {
    'Monitores:'
    Get-PnpDevice -Class Monitor -PresentOnly | ForEach-Object { "  {0}   [{1}]" -f ($_.FriendlyName -replace '^Generic Monitor \((.*)\)$', '$1'), $_.InstanceId }
    'Asignacion actual (digitalizador -> monitor):'
    Get-Mapping | ForEach-Object { "  $($_.Name)`n     -> $($_.Value)" }
    return
}

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin -and -not $DryRun) {
    if (-not $PSCommandPath) { throw 'Guarda el script en un archivo y ejecutalo desde ahi.' }
    $a = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" + $(if ($Digitizer) { " -Digitizer `"$Digitizer`"" } else { '' }) + $(if ($Monitor) { " -Monitor `"$Monitor`"" } else { '' }) + $(if ($TargetPath) { " -TargetPath `"$TargetPath`"" } else { '' }) + $(if ($Auto) { ' -Auto' } else { '' }) + $(if ($Restore) { ' -Restore' } else { '' })
    Start-Process powershell.exe -Verb RunAs -ArgumentList $a
    Write-Host 'Acepta el aviso de Windows (control de cuentas) para continuar.'
    return
}

if ($Restore) {
    if (-not (Test-Path $backup)) { throw "No hay copia anterior en $backup" }
    foreach ($m in (Get-Content $backup -Raw | ConvertFrom-Json)) { Set-ItemProperty -Path $key -Name $m.Name -Value $m.Value -Type String }
    Write-Host 'Asignacion anterior restaurada. Reinicia el dispositivo tactil o el PC para que se aplique.'
    if ($admin) { Read-Host 'Pulsa Enter para cerrar' }
    return
}

if ($TargetPath) {
    $target = $TargetPath
} else {
    if (-not $Monitor) { throw 'Indica el monitor con -Monitor (nombre de -List, por ejemplo T101G).' }
    $mon = Get-PnpDevice -Class Monitor -PresentOnly | Where-Object { $_.FriendlyName -match [regex]::Escape($Monitor) } | Select-Object -First 1
    if (-not $mon) { throw "No encontre un monitor llamado $Monitor. Usa -List." }
    # DISPLAY\RTK0098\5&817677B&1&UID4352 -> \\?\DISPLAY#RTK0098#5&817677b&1&UID4352#{guid}
    $parts = $mon.InstanceId.Split('\')
    $inst = $parts[2]; $uid = $inst.IndexOf('UID'); if ($uid -gt 0) { $inst = $inst.Substring(0, $uid).ToLower() + $inst.Substring($uid) }
    $target = "\\?\DISPLAY#$($parts[1])#$inst#{e6f07b5f-ee97-4a90-b076-33f57bf4eaa7}"
}
$vids = if ($Digitizer) { @($Digitizer) } elseif ($Auto -or $TargetPath) { Get-TouchVids } else { @('VID_27C0') }

$current = @(Get-Mapping)
$mine = @($current | Where-Object { $n = $_.Name; @($vids | Where-Object { $n -match [regex]::Escape($_) }).Count -gt 0 })
if ($mine.Count -eq 0) { throw "No hay ninguna asignacion para el digitalizador tactil ($($vids -join ', ')) en el registro (usa -List)." }

foreach ($m in $mine) { Write-Host "$($m.Name)`n   ahora: $($m.Value)`n   nuevo: $target" }
if ($DryRun) { Write-Host 'Dry run: no se cambio nada.'; return }

New-Item -ItemType Directory -Force (Split-Path $backup) | Out-Null
$current | ConvertTo-Json | Set-Content -Path $backup -Encoding UTF8
foreach ($m in $mine) { Set-ItemProperty -Path $key -Name $m.Name -Value $target -Type String }

# reiniciar los dispositivos tactiles para que Windows relea la asignacion
Get-PnpDevice -PresentOnly | Where-Object { $id = $_.InstanceId; $_.FriendlyName -match 't.ctil|touch' -and @($vids | Where-Object { $id -like "HID\$_*" }).Count -gt 0 } | ForEach-Object {
    Write-Host "Reiniciando $($_.InstanceId)"
    & pnputil.exe /restart-device "$($_.InstanceId)" | Out-Null
}
Write-Host 'Listo. Si el toque no cambia, reinicia el PC. Copia de lo anterior en:' $backup
if (-not $Auto -and -not $TargetPath) { Read-Host 'Pulsa Enter para cerrar' }
