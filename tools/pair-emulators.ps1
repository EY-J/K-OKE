param(
    [Parameter(Mandatory = $true)][string]$TvSerial,
    [Parameter(Mandatory = $true)][string]$PhoneSerial
)

function Get-Ui([string]$serial) {
    adb -s $serial shell uiautomator dump /sdcard/koke-ui.xml | Out-Null
    return (adb -s $serial shell cat /sdcard/koke-ui.xml)
}

function Tap-Bounds([string]$serial, [string]$bounds) {
    if ($bounds -notmatch '^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$') { throw "Invalid UI bounds: $bounds" }
    $x = [int](([int]$Matches[1] + [int]$Matches[3]) / 2)
    $y = [int](([int]$Matches[2] + [int]$Matches[4]) / 2)
    adb -s $serial shell input tap $x $y
}

function Tap-Description([string]$serial, [string]$description) {
    $ui = Get-Ui $serial
    $pattern = 'content-desc="' + [regex]::Escape($description) + '"[^>]*bounds="([^"]+)"'
    if ($ui -notmatch $pattern) { throw "UI button not found: $description" }
    Tap-Bounds $serial $Matches[1]
}

Tap-Description $PhoneSerial 'Paste offer (emulator)'
adb -s $TvSerial shell input keyevent 23
Start-Sleep -Milliseconds 700
$qrFile = Join-Path $env:TEMP 'koke-emulator-pair-qr.png'
adb -s $TvSerial shell screencap -p /sdcard/koke-pair-qr.png
adb -s $TvSerial pull /sdcard/koke-pair-qr.png $qrFile | Out-Null
$gradleCacheRoot = if ($env:GRADLE_USER_HOME) { $env:GRADLE_USER_HOME } else { Join-Path $env:USERPROFILE '.gradle' }
$jar = Get-ChildItem (Join-Path $gradleCacheRoot 'caches\modules-2\files-2.1\com.google.zxing\core\3.5.4') -Recurse -Filter 'core-3.5.4.jar' | Select-Object -First 1 -ExpandProperty FullName
if (-not $jar) { throw 'ZXing core JAR not found; build the TV app first.' }
$classDirectory = Join-Path $env:TEMP 'koke-qr-classes'
New-Item -ItemType Directory -Path $classDirectory -Force | Out-Null
& javac -cp $jar -d $classDirectory (Join-Path $PSScriptRoot 'DecodeQr.java')
if ($LASTEXITCODE -ne 0) { throw 'TV QR decoder compilation failed.' }
$payload = & java -cp "${jar};${classDirectory}" DecodeQr $qrFile
if ($LASTEXITCODE -ne 0 -or -not $payload) { throw 'TV QR decode failed.' }

$ui = Get-Ui $PhoneSerial
if ($ui -notmatch 'class="android.widget.EditText"[^>]*bounds="([^"]+)"') { throw 'Offer input not found.' }
Tap-Bounds $PhoneSerial $Matches[1]
for ($index = 0; $index -lt $payload.Length; $index += 80) {
    adb -s $PhoneSerial shell input text $payload.Substring($index, [Math]::Min(80, $payload.Length - $index))
}
$ui = Get-Ui $PhoneSerial
if ($ui -notmatch 'text="([^"]*)"[^>]*class="android.widget.EditText"' -or $Matches[1] -ne $payload) {
    throw 'Offer input did not match the decoded QR.'
}
Tap-Description $PhoneSerial 'Review'
Tap-Description $PhoneSerial 'Pair'
Start-Sleep -Seconds 2
$ui = Get-Ui $PhoneSerial
if ($ui -notmatch 'Connection: connected' -and $ui -notmatch 'TV: K-OKE TV . connected') {
    throw 'Phone did not report connected.'
}
Write-Output 'PASS: decoded TV QR offer paired through phone emulator input fallback.'
