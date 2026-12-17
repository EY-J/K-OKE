param(
    [string]$TvSerial,
    [string]$LanAddress,
    [ValidateRange(1025,65535)][int]$RelayPort = 18767,
    [switch]$ProbeOnly
)

$ErrorActionPreference = 'Stop'
if ($RelayPort -in @(8766,18766)) { throw 'Choose a relay port other than the TV or ADB-forward port.' }

$devices = @(& adb devices -l)
if ($LASTEXITCODE -ne 0) { throw 'ADB device discovery failed.' }
$emulators = @($devices | Where-Object { $_ -match '^(emulator-\d+)\s+device(?:\s|$)' } |
    ForEach-Object { ($_ -split '\s+')[0] })
$tvSerials = @()
foreach ($serial in $emulators) {
    $features = @(& adb -s $serial shell pm list features)
    if ($LASTEXITCODE -eq 0 -and @($features | Where-Object {
        $_ -match '^feature:android\.(software\.leanback|hardware\.type\.television)$'
    }).Count -gt 0) { $tvSerials += $serial }
}
if ($TvSerial) {
    if ($TvSerial -notin $tvSerials) { throw 'The selected serial is not a connected TV emulator.' }
    $tv = $TvSerial
} elseif ($tvSerials.Count -eq 1) {
    $tv = $tvSerials[0]
} else {
    throw 'Select exactly one running TV emulator with -TvSerial emulator-XXXX.'
}

$lanCandidates = @([Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() |
    Where-Object { $_.OperationalStatus -eq 'Up' -and $_.NetworkInterfaceType -in @('Wireless80211','Ethernet') } |
    ForEach-Object { $_.GetIPProperties().UnicastAddresses } |
    Where-Object { $_.Address.AddressFamily -eq 'InterNetwork' -and
        -not [Net.IPAddress]::IsLoopback($_.Address) -and
        -not $_.Address.IPAddressToString.StartsWith('169.254.') } |
    ForEach-Object { $_.Address.IPAddressToString } | Select-Object -Unique)
if ($LanAddress) {
    if ($LanAddress -notin $lanCandidates) { throw 'The selected LAN IPv4 is not on an active Wi-Fi or Ethernet interface.' }
} elseif ($lanCandidates.Count -eq 1) {
    $LanAddress = $lanCandidates[0]
} else {
    throw 'Choose the laptop Wi-Fi IPv4 with -LanAddress. No address was guessed.'
}

& (Join-Path $PSScriptRoot 'connect-emulator-session.ps1') -TvSerial $tv | Out-Null
if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw 'The ADB forward is unavailable.' }

$gradleHome = if ($env:GRADLE_USER_HOME) { $env:GRADLE_USER_HOME } else {
    Join-Path $env:USERPROFILE '.gradle'
}
$jar = Get-ChildItem -Path (Join-Path $gradleHome 'caches\modules-2\files-2.1\com.google.zxing\core\3.5.4') `
    -Filter 'core-3.5.4.jar' -Recurse -File -ErrorAction Stop |
    Select-Object -First 1 -ExpandProperty FullName
if (-not $jar) { throw 'The existing ZXing dependency is unavailable.' }

$tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$tempDir = [IO.Path]::GetFullPath((Join-Path $tempRoot ('koke-phone-relay-' + [Guid]::NewGuid().ToString('N'))))
if ([IO.Path]::GetDirectoryName($tempDir).TrimEnd('\') -ine $tempRoot.TrimEnd('\') -or
    [IO.Path]::GetFileName($tempDir) -notmatch '^koke-phone-relay-[0-9a-f]{32}$') {
    throw 'Unsafe temporary directory.'
}
New-Item -ItemType Directory -Path $tempDir | Out-Null
$remoteImage = '/sdcard/koke-phone-relay.png'
$remoteUi = '/sdcard/koke-phone-relay-ui.xml'
$localImage = Join-Path $tempDir 'tv.png'
$qrImage = Join-Path $tempDir 'phone-qr.png'
$relay = $null
$form = $null
$qrBitmap = $null
try {
    & javac -cp $jar -d $tempDir (Join-Path $PSScriptRoot 'DecodeQr.java') `
        (Join-Path $PSScriptRoot 'EncodeQr.java') 2>$null
    if ($LASTEXITCODE -ne 0) { throw 'QR helpers could not be compiled.' }

    Add-Type -Path (Join-Path $PSScriptRoot 'LocalTcpRelay.cs')
    $relay = [KokeLocalTcpRelay]::new($LanAddress, $RelayPort)
    try { $relay.Start() }
    catch { throw "The LAN endpoint $($LanAddress):$RelayPort cannot be opened. Check for a port conflict." }

    & adb -s $tv shell uiautomator dump $remoteUi *> $null
    if ($LASTEXITCODE -ne 0) { throw 'The TV join screen is not available.' }
    $ui = [string]::Join('', @(& adb -s $tv shell cat $remoteUi))
    if ($LASTEXITCODE -ne 0) { throw 'The TV UI could not be inspected.' }
    $qrNode = [regex]::Match($ui, '<node[^>]*content-desc="Short-lived TV pairing QR code"[^>]*>')
    $bounds = [regex]::Match($qrNode.Value, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
    if (-not $bounds.Success) { throw 'The TV is not showing an active invitation QR.' }
    & adb -s $tv shell screencap -p $remoteImage *> $null
    if ($LASTEXITCODE -ne 0) { throw 'TV screen capture failed.' }
    try {
        $ErrorActionPreference = 'Continue' # ADB reports successful byte counts on stderr.
        & adb -s $tv pull $remoteImage $localImage *> $null
    } finally { $ErrorActionPreference = 'Stop' }
    if ($LASTEXITCODE -ne 0) { throw 'TV screen capture could not be transferred.' }
    $x1 = [int]$bounds.Groups[1].Value; $y1 = [int]$bounds.Groups[2].Value
    $x2 = [int]$bounds.Groups[3].Value; $y2 = [int]$bounds.Groups[4].Value
    $encoded = & java -cp "$tempDir;$jar" DecodeQr $localImage $x1 $y1 ($x2-$x1) ($y2-$y1) 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $encoded) { throw 'The live TV invitation QR could not be decoded.' }
    Remove-Item -LiteralPath $localImage -Force
    & adb -s $tv shell rm -f $remoteImage $remoteUi *> $null
    $base64 = $encoded.Replace('-', '+').Replace('_', '/')
    $base64 = $base64.PadRight([int][Math]::Ceiling($base64.Length / 4.0) * 4, '=')
    $invitation = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($base64)) |
        ConvertFrom-Json -ErrorAction Stop
    if ($invitation.protocol_version -ne 2 -or $invitation.type -ne 'session.invitation' -or
        $invitation.endpoint -ne 'wss://10.0.2.2:18766' -or $invitation.bridge -ne $true -or
        $invitation.pin_required -ne $true -or -not $invitation.cert_sha256) {
        throw 'The TV invitation is not the expected certificate-pinned emulator invitation.'
    }
    $remaining = [long]$invitation.expires_at_ms - [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    if ($remaining -lt 60000) { throw 'The invitation is about to expire. Wait for the TV to refresh its QR, then rerun.' }
    $endpoint = "wss://$($LanAddress):$RelayPort"
    $invitation.endpoint = $endpoint
    $invitation.bridge = $false
    $payload = $invitation | ConvertTo-Json -Compress -Depth 10
    $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($payload)).TrimEnd('=').Replace('+','-').Replace('/','_')
    $encoded | & java -cp "$tempDir;$jar" EncodeQr $qrImage 2>$null
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $qrImage)) {
        throw 'The physical-phone QR image could not be generated.'
    }
    $roundTrip = & java -cp "$tempDir;$jar" DecodeQr $qrImage 2>$null
    if ($LASTEXITCODE -ne 0 -or $roundTrip -ne $encoded) {
        throw 'The physical-phone QR image did not decode to the expected invitation.'
    }

    $flutterLine = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..\mobile_app\android\local.properties') |
        Where-Object { $_ -match '^flutter\.sdk=' } | Select-Object -First 1
    if (-not $flutterLine) { throw 'The local Flutter SDK path is not configured.' }
    $flutterRoot = ($flutterLine -replace '^flutter\.sdk=', '').Replace('\\','\')
    $dart = Join-Path $flutterRoot 'bin\cache\dart-sdk\bin\dart.exe'
    if (-not (Test-Path -LiteralPath $dart)) { throw 'The configured Flutter SDK has no Dart runtime.' }
    Push-Location (Join-Path $PSScriptRoot '..\mobile_app')
    try {
        $payload | & $dart tool\probe_v2_wss.dart
        if ($LASTEXITCODE -ne 0) { throw 'Pinned WSS probe through the LAN relay failed.' }
    } finally { Pop-Location }
    $payload = $null; $encoded = $null; $invitation = $null

    Write-Output "Physical-phone bridge ready: $endpoint -> TV emulator $tv port 8766."
    if ($ProbeOnly) {
        Write-Output 'Probe completed. No QR window was opened and the relay has stopped.'
        return
    }
    Write-Output 'The laptop and phone must be on the same reachable Wi-Fi/LAN. Scan the QR shown on the laptop, then enter the guest PIN shown on the TV.'
    Write-Output 'Keep the QR window open while the phone uses the TV. Closing it stops the relay. Rerun after the QR expires.'

    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    $form = [Windows.Forms.Form]::new()
    $form.Text = 'K-OKE - Physical Phone to TV Emulator'
    $form.ClientSize = [Drawing.Size]::new(560, 615)
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $heading = [Windows.Forms.Label]::new()
    $heading.Text = 'Scan this QR with the physical phone'
    $heading.AutoSize = $false
    $heading.TextAlign = 'MiddleCenter'
    $heading.Font = [Drawing.Font]::new('Segoe UI', 16, [Drawing.FontStyle]::Bold)
    $heading.SetBounds(10, 8, 540, 40)
    $picture = [Windows.Forms.PictureBox]::new()
    $picture.SizeMode = 'Zoom'
    $picture.SetBounds(35, 55, 490, 490)
    $source = [Drawing.Image]::FromFile($qrImage)
    try { $qrBitmap = [Drawing.Bitmap]::new($source) } finally { $source.Dispose() }
    $picture.Image = $qrBitmap
    # A tool-launched WinForms window can be hidden from the user's desktop.
    # Keep this short-lived image in the per-user temp directory until shutdown
    # so the user can open it explicitly through File Explorer or Win+R.
    Write-Output "If the QR window is not visible, open this temporary image on the laptop: $qrImage"
    $footer = [Windows.Forms.Label]::new()
    $footer.Text = "Use the current guest PIN on the TV. Bridge: $($LanAddress):$RelayPort"
    $footer.AutoSize = $false
    $footer.TextAlign = 'MiddleCenter'
    $footer.Font = [Drawing.Font]::new('Segoe UI', 10)
    $footer.SetBounds(10, 555, 540, 42)
    $form.Controls.AddRange(@($heading,$picture,$footer))
    [void]$form.ShowDialog()
} finally {
    if ($qrBitmap) { $qrBitmap.Dispose() }
    if ($form) { $form.Dispose() }
    if ($relay) { $relay.Dispose() }
    & adb -s $tv shell rm -f $remoteImage $remoteUi *> $null
    if (Test-Path -LiteralPath $tempDir) {
        Get-ChildItem -LiteralPath $tempDir -File | ForEach-Object {
            Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
        }
        Remove-Item -LiteralPath $tempDir -Force -ErrorAction SilentlyContinue
    }
    $payload = $null; $encoded = $null; $invitation = $null
}
