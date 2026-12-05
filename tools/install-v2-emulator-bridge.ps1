# Current-user autostart for the emulator-only V2 WSS ADB bridge. No admin rights.
$ErrorActionPreference = 'Stop'
$watcher = (Resolve-Path (Join-Path $PSScriptRoot 'keep-v2-emulator-bridge.ps1')).Path
$powerShell = (Get-Command powershell.exe -ErrorAction Stop).Source
$command = '"' + $powerShell + '" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $watcher + '"'
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
New-ItemProperty -Path $runKey -Name 'KokeV2EmulatorBridge' -Value $command -PropertyType String -Force | Out-Null
Start-Process -FilePath $powerShell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass',
    '-WindowStyle', 'Hidden', '-File', ('"' + $watcher + '"')) -WindowStyle Hidden
Write-Host 'K-OKE emulator bridge monitor installed for this Windows user.'