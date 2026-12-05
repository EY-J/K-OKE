param([string]$TvSerial)

$ErrorActionPreference = 'Stop'
$hostPort = 18766
$tvPort = 8766 # The QR advertises 18766 on the host; V2SecureServer listens on 8766 in the TV.

function Find-Adb {
    $localProperties = Join-Path $PSScriptRoot '..\tv_app\local.properties'
    $sdkPaths = @()
    if (Test-Path -LiteralPath $localProperties) {
        $sdkLine = Get-Content -LiteralPath $localProperties | Where-Object { $_ -match '^sdk\.dir=' } | Select-Object -First 1
        if ($sdkLine) { $sdkPaths += ($sdkLine -replace '^sdk\.dir=', '').Trim().Replace('\:', ':').Replace('\\', '\') }
    }
    if ($env:ANDROID_SDK_ROOT) { $sdkPaths += $env:ANDROID_SDK_ROOT }
    if ($env:ANDROID_HOME) { $sdkPaths += $env:ANDROID_HOME }
    foreach ($sdkPath in $sdkPaths) {
        $candidate = Join-Path $sdkPath 'platform-tools\adb.exe'
        if (Test-Path -LiteralPath $candidate) { return (Resolve-Path -LiteralPath $candidate).Path }
    }
    $onPath = Get-Command adb.exe -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }
    throw 'ADB was not found. Configure the project Android SDK or ANDROID_SDK_ROOT.'
}

$adb = Find-Adb
$deviceLines = @(& $adb devices -l)
if ($LASTEXITCODE -ne 0) { throw 'ADB device discovery failed.' }
$serials = @($deviceLines | Where-Object { $_ -match '^(emulator-\d+)\s+device(?:\s|$)' } |
    ForEach-Object { ($_ -split '\s+')[0] })
if ($serials.Count -eq 0) { throw 'No running Android emulators were found.' }

$tvSerials = @()
foreach ($serial in $serials) {
    $features = @(& $adb -s $serial shell pm list features)
    if ($LASTEXITCODE -ne 0) { throw "Could not identify emulator $serial." }
    if (@($features | Where-Object { $_ -match '^feature:android\.(software\.leanback|hardware\.type\.television)$' }).Count -gt 0) {
        $tvSerials += $serial
    }
}
if ($TvSerial) {
    if ($TvSerial -notin $tvSerials) { throw 'The selected serial is not a connected TV emulator.' }
    $tv = $TvSerial
} elseif ($tvSerials.Count -eq 1) {
    $tv = $tvSerials[0]
} else {
    throw 'TV emulator selection is ambiguous. Rerun with -TvSerial emulator-XXXX.'
}
$phones = @($serials | Where-Object { $_ -ne $tv -and $_ -notin $tvSerials })

$socketTable = @(& $adb -s $tv shell cat /proc/net/tcp /proc/net/tcp6)
if ($LASTEXITCODE -ne 0 -or
    @($socketTable | Where-Object { $_ -match ':223E\s+\S+:\S+\s+0A\s' }).Count -eq 0) {
    throw 'The TV V2 secure listener is not listening on port 8766. Open the TV app before bridging.'
}

$forwards = @(& $adb forward --list)
if ($LASTEXITCODE -ne 0) { throw 'Could not inspect ADB forwarding.' }
$portRules = @($forwards | Where-Object { $_ -match '^\S+\s+tcp:18766\s+\S+$' })
$expected = "$tv tcp:$hostPort tcp:$tvPort"
if ($portRules.Count -gt 0 -and ($portRules.Count -ne 1 -or $portRules[0] -ne $expected)) {
    throw 'Host port 18766 belongs to a different ADB forward. Resolve the conflict manually; no rule was changed.'
}
if ($portRules.Count -eq 0) {
    $listener = Get-NetTCPConnection -LocalPort $hostPort -State Listen -ErrorAction SilentlyContinue
    if ($listener) { throw 'Host port 18766 is already in use. No process was stopped.' }
    & $adb -s $tv forward --no-rebind "tcp:$hostPort" "tcp:$tvPort" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Could not create the emulator WSS forward.' }
}

$confirmed = @(& $adb forward --list)
if ($LASTEXITCODE -ne 0 -or $expected -notin $confirmed) { throw 'ADB did not confirm the expected forward.' }
$client = [Net.Sockets.TcpClient]::new()
try {
    $connect = $client.ConnectAsync('127.0.0.1', $hostPort)
    if (-not $connect.Wait(1500) -or -not $client.Connected) {
        throw 'The host bridge is configured, but the TV V2 listener is not reachable.'
    }
} finally { $client.Dispose() }

Write-Output "V2 emulator bridge ready: $tv host tcp:$hostPort -> TV tcp:$tvPort."
Write-Output "Phone emulators: $(if ($phones.Count) { $phones -join ', ' } else { 'none running' })."
Write-Output 'Use the current TV QR and guest PIN. Pinned WSS and join authentication remain required.'
