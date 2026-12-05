param([Parameter(Mandatory = $true)][string]$TvSerial)

$ErrorActionPreference = 'Stop'
if ($TvSerial -notmatch '^emulator-\d+$') { throw 'Use a connected TV emulator serial.' }
$rules = @(& adb forward --list)
if ($LASTEXITCODE -ne 0 -or -not ($rules | Where-Object { $_ -eq "$TvSerial tcp:18766 tcp:8766" })) {
    throw 'The selected TV must own tcp:18766 -> tcp:8766 before probing WSS.'
}
$gradleHome = if ($env:GRADLE_USER_HOME) { $env:GRADLE_USER_HOME } else {
    Join-Path $env:USERPROFILE '.gradle'
}
$jar = Get-ChildItem -Path (Join-Path $gradleHome 'caches\modules-2\files-2.1\com.google.zxing\core\3.5.4') `
    -Filter 'core-3.5.4.jar' -Recurse -File -ErrorAction Stop | Select-Object -First 1 -ExpandProperty FullName
if (-not $jar) { throw 'The existing ZXing core 3.5.4 Gradle dependency is unavailable.' }
$tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$tempDir = [IO.Path]::GetFullPath((Join-Path $tempRoot ("koke-v2-probe-" + [Guid]::NewGuid().ToString('N'))))
if ([IO.Path]::GetDirectoryName($tempDir).TrimEnd('\') -ine $tempRoot.TrimEnd('\') -or
    [IO.Path]::GetFileName($tempDir) -notmatch '^koke-v2-probe-[0-9a-f]{32}$') {
    throw 'Unsafe temporary probe directory.'
}
New-Item -ItemType Directory -Path $tempDir | Out-Null
$remoteImage = '/sdcard/koke-v2-probe.png'
$remoteUi = '/sdcard/koke-v2-probe-ui.xml'
$localImage = Join-Path $tempDir 'tv.png'
try {
    Write-Verbose 'Inspecting live TV QR bounds.'
    & adb -s $TvSerial shell uiautomator dump $remoteUi *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect the current TV QR image bounds.' }
    $ui = [string]::Join('', @(& adb -s $TvSerial shell cat $remoteUi))
    if ($LASTEXITCODE -ne 0) { throw 'Could not read the current TV UI hierarchy.' }
    $qrNode = [regex]::Match($ui, '<node[^>]*content-desc="Short-lived TV pairing QR code"[^>]*>')
    $bounds = [regex]::Match($qrNode.Value, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
    if (-not $bounds.Success) { throw 'The current TV join screen does not expose a live QR image.' }
    $x1 = [int]$bounds.Groups[1].Value; $y1 = [int]$bounds.Groups[2].Value
    $x2 = [int]$bounds.Groups[3].Value; $y2 = [int]$bounds.Groups[4].Value
    Write-Verbose 'Capturing the live TV QR image.'
    & adb -s $TvSerial shell screencap -p $remoteImage *> $null
    if ($LASTEXITCODE -ne 0) { throw 'TV screen capture failed.' }
    try {
        $ErrorActionPreference = 'Continue' # adb pull reports successful byte counts on stderr.
        & adb -s $TvSerial pull $remoteImage $localImage *> $null
    } finally { $ErrorActionPreference = 'Stop' }
    if ($LASTEXITCODE -ne 0) { throw 'Could not transfer TV screen capture.' }
    Write-Verbose 'Decoding only the live QR image.'
    & javac -cp $jar -d $tempDir (Join-Path $PSScriptRoot 'DecodeQr.java') 2>$null
    if ($LASTEXITCODE -ne 0) { throw 'QR decoder compilation failed.' }
    $encoded = & java -cp "$tempDir;$jar" DecodeQr $localImage $x1 $y1 ($x2 - $x1) ($y2 - $y1) 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $encoded) { throw 'Could not decode the current TV QR.' }
    $base64 = $encoded.Replace('-', '+').Replace('_', '/')
    $base64 = $base64.PadRight([int][Math]::Ceiling($base64.Length / 4.0) * 4, '=')
    $qr = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($base64)) |
        ConvertFrom-Json -ErrorAction Stop
    if ($qr.protocol_version -ne 2 -or $qr.type -ne 'session.invitation' -or
        $qr.endpoint -ne 'wss://10.0.2.2:18766' -or $qr.bridge -ne $true -or
        $qr.pin_required -ne $true -or -not $qr.cert_sha256) {
        throw 'Current TV QR does not advertise the expected secure emulator endpoint.'
    }
    if ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() -ge $qr.expires_at_ms) {
        throw 'Current TV QR has expired; wait for a fresh QR and rerun.'
    }

    Write-Verbose 'Checking pinned TLS and WSS without joining.'
    $flutterProperties = Join-Path $PSScriptRoot '..\mobile_app\android\local.properties'
    $flutterLine = Get-Content -LiteralPath $flutterProperties |
        Where-Object { $_ -match '^flutter\.sdk=' } | Select-Object -First 1
    if (-not $flutterLine) { throw 'The local Flutter SDK path is not configured.' }
    $flutterRoot = ($flutterLine -replace '^flutter\.sdk=', '').Replace('\\', '\')
    $dart = Join-Path $flutterRoot 'bin\cache\dart-sdk\bin\dart.exe'
    if (-not (Test-Path -LiteralPath $dart)) { throw 'The configured Flutter SDK has no Dart runtime.' }
    Push-Location (Join-Path $PSScriptRoot '..\mobile_app')
    try {
        # The Dart probe uses the existing crypto dependency and applies the QR pin.
        # Only this in-memory pipeline carries the short-lived invitation.
        $qr | ConvertTo-Json -Compress | & $dart tool\probe_v2_wss.dart
        if ($LASTEXITCODE -ne 0) { throw 'Pinned WSS probe failed.' }
    } finally { Pop-Location }
} finally {
    & adb -s $TvSerial shell rm -f $remoteImage *> $null
    & adb -s $TvSerial shell rm -f $remoteUi *> $null
    Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    $encoded = $null; $qr = $null
}
