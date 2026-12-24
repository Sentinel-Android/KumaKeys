$ErrorActionPreference = 'Stop'
$adb = Join-Path $PSScriptRoot 'platform-tools\adb.exe'
if (-not (Test-Path -LiteralPath $adb)) {
    $command = Get-Command adb.exe -ErrorAction SilentlyContinue
    if ($null -eq $command) { throw 'ADB was not found. Extract the entire USB tools ZIP before running this script.' }
    $adb = $command.Source
}
& $adb start-server | Out-Null
$state = (& $adb -d get-state 2>&1 | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $state -ne 'device') {
    throw 'Connect exactly one Android phone with a USB cable, enable USB debugging, and approve the phone authorization prompt. Disconnect other USB Android devices, then retry.'
}
$destination = Join-Path $PSScriptRoot ('Controller-Diagnostics-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $destination -ErrorAction Stop | Out-Null
$remote = '/sdcard/Android/data/dev.aditusan.devicecontroller/files/controller-diagnostics.txt'
& $adb -d pull $remote (Join-Path $destination 'controller-diagnostics.txt')
if ($LASTEXITCODE -ne 0) { throw 'The diagnostic file is unavailable. Open Device Controller, enable the keyboard once, tap Copy diagnostics, and retry. The phone does not need Internet access.' }
$model = (& $adb -d shell getprop ro.product.model | Out-String).Trim()
$android = (& $adb -d shell getprop ro.build.version.release | Out-String).Trim()
@("Device Controller 0.1.0", "Device: $model", "Android: $android", "Exported: $([DateTime]::UtcNow.ToString('o'))") |
    Set-Content -LiteralPath (Join-Path $destination 'device.txt') -Encoding UTF8
Write-Host ('Saved diagnostics in ' + $destination)
Invoke-Item -LiteralPath $destination
