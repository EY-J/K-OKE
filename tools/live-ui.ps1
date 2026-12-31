param(
    [Parameter(Mandatory)]
    [ValidateSet('Phone', 'TV')]
    [string]$App,

    [ValidatePattern('^[^-\s]\S*$')]
    [string]$DeviceId,

    [ValidateSet('Check', 'InstallDebug', 'AttachPhone')]
    [string]$Action = 'Check',

    [string]$ApkPath,

    [switch]$UsePhoneYouTubeConfig
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if ($Action -eq 'InstallDebug' -and -not $ApkPath) {
    throw 'Pass the locally built Debug APK with -ApkPath.'
}
if ($Action -eq 'AttachPhone' -and $App -ne 'Phone') {
    throw 'Use Android Studio Live Edit or Apply Changes for the TV.'
}
if ($UsePhoneYouTubeConfig -and $Action -ne 'AttachPhone') {
    throw '-UsePhoneYouTubeConfig applies only to AttachPhone.'
}

$repository = Split-Path -Parent $PSScriptRoot
$package = if ($App -eq 'Phone') { 'com.koke.mobile' } else { 'com.koke.tv' }
$sdkRoots = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, (Join-Path $env:LOCALAPPDATA 'Android\Sdk'))
$sdk = $sdkRoots | Where-Object {
    $_ -and (Test-Path -LiteralPath (Join-Path $_ 'platform-tools\adb.exe') -PathType Leaf)
} | Select-Object -First 1
if (-not $sdk) { throw 'ADB was not found. Set ANDROID_HOME to the local Android SDK.' }
$adb = Join-Path $sdk 'platform-tools\adb.exe'

function Invoke-DeviceAdb([string[]]$Arguments) {
    $output = & $adb -s $DeviceId @Arguments
    if ($LASTEXITCODE -ne 0) { throw "ADB command failed on $DeviceId." }
    return $output
}

$devices = & $adb devices -l
if ($LASTEXITCODE -ne 0) { throw 'ADB could not list connected devices.' }
if (!$DeviceId) {
    if ($Action -ne 'AttachPhone') { throw 'Pass -DeviceId to select the target for this action.' }
    $testPhones = @(foreach ($line in $devices) {
        if ($line -match '^(emulator-\d+)\s+device(?:\s|$)') {
            $serial = $Matches[1]
            $avdName = & $adb -s $serial shell getprop ro.boot.qemu.avd_name
            if ($LASTEXITCODE -eq 0 -and ($avdName -join '').Trim() -ceq 'TEST') { $serial }
        }
    })
    if ($testPhones.Count -ne 1) {
        throw 'Start the authorized TEST Phone emulator, or pass its ADB serial using -DeviceId.'
    }
    $DeviceId = $testPhones[0]
    Write-Host "Detected TEST Phone emulator at $DeviceId."
}
$escapedDevice = [regex]::Escape($DeviceId)
if (-not ($devices -match "^$escapedDevice\s+device(?:\s|$)")) {
    throw 'Use adb devices -l to get the serial of a running, authorized device.'
}
$features = Invoke-DeviceAdb -Arguments @('shell', 'pm', 'list', 'features')
$isTv = [bool]($features -match '^feature:android\.(software\.leanback|hardware\.type\.television)$')
if ($isTv -ne ($App -eq 'TV')) {
    throw 'The selected ADB device does not match the requested Phone or TV role.'
}
$model = (Invoke-DeviceAdb -Arguments @('shell', 'getprop', 'ro.product.model')) -join ''
$api = (Invoke-DeviceAdb -Arguments @('shell', 'getprop', 'ro.build.version.sdk')) -join ''
Write-Host "$App target $DeviceId ($model, API $api)."

$known = Invoke-DeviceAdb -Arguments @('shell', 'pm', 'list', 'packages', '-u', $package)
$installed = $known -contains "package:$package"
if ($installed) {
    $details = (Invoke-DeviceAdb -Arguments @('shell', 'dumpsys', 'package', $package)) -join [Environment]::NewLine
    if ($details -notmatch '(?m)^\s*(?:pkgFlags|flags)=\[[^\]\r\n]*\bDEBUGGABLE\b') {
        throw "$package exists but is not debuggable. Use a separate approved test device or AVD for the Debug app."
    }
    $version = [regex]::Match($details, '(?m)^\s*versionName=(\S+)').Groups[1].Value
    Write-Host "Installed debug package $package $version."
} else {
    Write-Host "$package is absent on the selected device."
}

if ($Action -eq 'Check' -and -not $ApkPath) {
    Write-Host 'Read-only check complete. Pass -ApkPath to verify the Debug APK and signer.'
    return
}

if ($Action -eq 'InstallDebug' -or $Action -eq 'Check') {
    $apk = (Resolve-Path -LiteralPath $ApkPath).Path
    $buildTools = Get-ChildItem -LiteralPath (Join-Path $sdk 'build-tools') -Directory |
        Where-Object {
            $_.Name -match '^\d+\.\d+\.\d+$' -and
            (Test-Path -LiteralPath (Join-Path $_.FullName 'aapt.exe')) -and
            (Test-Path -LiteralPath (Join-Path $_.FullName 'apksigner.bat'))
        } | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
    if (-not $buildTools) { throw 'Install Android SDK Build Tools with aapt and apksigner.' }
    $aapt = Join-Path $buildTools.FullName 'aapt.exe'
    $apksigner = Join-Path $buildTools.FullName 'apksigner.bat'
    $metadata = & $aapt dump badging $apk
    $escapedPackage = [regex]::Escape($package)
    if ($LASTEXITCODE -ne 0 -or
        -not ($metadata -match "^package: name='$escapedPackage' ") -or
        -not ($metadata -contains 'application-debuggable')) {
        throw "The APK must be a debuggable $package build."
    }

    function Get-ApkCertificate([string]$Path) {
        $report = & $apksigner verify --print-certs $Path
        if ($LASTEXITCODE -ne 0) { throw 'APK signature verification failed.' }
        $signers = [regex]::Matches(($report -join [Environment]::NewLine),
            '(?im)^Signer #\d+ certificate SHA-256 digest:\s*([a-f0-9]{64})')
        if ($signers.Count -ne 1) { throw 'Expected one verified APK signer.' }
        return $signers[0].Groups[1].Value.ToUpperInvariant()
    }

    $newSigner = Get-ApkCertificate $apk
    if ($installed) {
        $base = @(Invoke-DeviceAdb -Arguments @('shell', 'pm', 'path', $package) |
            Where-Object { $_ -like 'package:*/base.apk' })
        if ($base.Count -ne 1) { throw 'The installed base APK could not be identified.' }
        $tempApk = [IO.Path]::Combine([IO.Path]::GetTempPath(), ('koke-live-' + [guid]::NewGuid() + '.apk'))
        try {
            # adb pull writes its normal transfer status to stderr.
            $oldPreference = $ErrorActionPreference
            try {
                $ErrorActionPreference = 'Continue'
                Invoke-DeviceAdb -Arguments @('pull', $base[0].Substring(8), $tempApk) | Out-Null
            } finally {
                $ErrorActionPreference = $oldPreference
            }
            if ((Get-ApkCertificate $tempApk) -ne $newSigner) {
                throw 'Debug APK signing certificate differs from the installed app. Installation stopped.'
            }
        } finally {
            if (Test-Path -LiteralPath $tempApk -PathType Leaf) { Remove-Item -LiteralPath $tempApk }
        }
    }

    if ($Action -eq 'Check') {
        Write-Host "Verified Debug APK for $package and signing compatibility on $DeviceId."
    } else {
        Invoke-DeviceAdb -Arguments @('install', '-r', $apk)
    }
    return
}

if (-not $installed) { throw 'Install the Debug Phone APK with -Action InstallDebug first.' }
$flutterBin = Split-Path -Parent (Get-Command flutter.bat -ErrorAction Stop).Source
$dart = Join-Path $flutterBin 'cache/dart-sdk/bin/dart.exe'
$flutterSnapshot = Join-Path $flutterBin 'cache/flutter_tools.snapshot'
$flutterPackages = Join-Path (Split-Path -Parent $flutterBin) 'packages/flutter_tools/.dart_tool/package_config.json'
foreach ($requiredFile in @($dart, $flutterSnapshot, $flutterPackages)) {
    if (!(Test-Path -LiteralPath $requiredFile -PathType Leaf)) {
        throw 'The local Flutter SDK tool cache is missing. Run flutter --version and retry.'
    }
}
$phoneDir = Join-Path $repository 'mobile_app'
$attachArgs = @('attach', '--machine', '--debug', '-d', $DeviceId, '--app-id', $package)
if ($UsePhoneYouTubeConfig) {
    $config = Join-Path $phoneDir '.env.youtube.json'
    if (-not (Test-Path -LiteralPath $config -PathType Leaf)) {
        throw 'The existing ignored Phone YouTube configuration is unavailable.'
    }
    $attachArgs += "--dart-define-from-file=$config"
}

$launch = Invoke-DeviceAdb -Arguments @('shell', 'am', 'start', '-n', "$package/.MainActivity")
if ($launch -match '^Error') { throw 'Android could not open the Debug Phone app.' }
function Find-PhoneVmUrl {
    for ($attempt = 0; $attempt -lt 16; $attempt++) {
        $phoneProcess = (& $adb -s $DeviceId shell pidof $package) -join ''
        if ($phoneProcess -match '^\d+$') {
            $announcement = Invoke-DeviceAdb -Arguments @('logcat', '-d', "--pid=$phoneProcess", '-s', 'flutter:I') |
                Select-String 'Dart VM service is listening|Dart VM Service listening' | Select-Object -Last 1
            if ($announcement -and $announcement.Line -match 'http://(?:127\.0\.0\.1|localhost|\[::1\]):\d{1,5}/[A-Za-z0-9_+=/-]*') {
                $url = $Matches[0]
                $currentProcess = (& $adb -s $DeviceId shell pidof $package) -join ''
                if ($currentProcess -eq $phoneProcess) { return $url }
            }
        }
        Start-Sleep -Milliseconds 500
    }
    throw 'The running Phone process did not announce a Dart VM Service URL. Open K-OKE and retry.'
}

function Send-FlutterRequest($process, [int]$id, [string]$method, [hashtable]$parameters) {
    $request = @{ id = $id; method = $method; params = $parameters }
    $process.StandardInput.WriteLine((ConvertTo-Json -InputObject @($request) -Compress -Depth 4))
    $process.StandardInput.Flush()
}

function Invoke-PhoneAttach([string[]]$arguments, [int]$timeoutSeconds) {
    # Flutter machine mode provides a ready event and accepts the same live
    # commands over stdin. Keep raw tool output out of the terminal.
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $dart
    $start.Arguments = (@("--packages=$flutterPackages", $flutterSnapshot) + $arguments |
        ForEach-Object { '"{0}"' -f $_ }) -join ' '
    $start.WorkingDirectory = $phoneDir
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($start)
    try {
        $process.BeginErrorReadLine()
        $line = $process.StandardOutput.ReadLineAsync()
        $timer = [Diagnostics.Stopwatch]::StartNew()
        $appId = $null
        $attached = $false
        $pending = $null
        $readKey = $null
        $inputStream = $null
        $keyByte = [byte[]]::new(1)
        if ([Console]::IsInputRedirected) { $inputStream = [Console]::OpenStandardInput() }
        while ($attached -or $timer.Elapsed.TotalSeconds -lt $timeoutSeconds) {
            if ($line.IsCompleted) {
                $json = $line.GetAwaiter().GetResult()
                if ($null -eq $json) { return $attached }
                $line = $process.StandardOutput.ReadLineAsync()
                if ($json -match '^\[') {
                    foreach ($message in (ConvertFrom-Json -InputObject $json -ErrorAction SilentlyContinue)) {
                        if ($message.PSObject.Properties['event']) {
                            if ($message.event -eq 'app.start' -and $message.params.deviceId -eq $DeviceId) {
                                $appId = $message.params.appId
                            }
                            if ($message.event -eq 'app.started' -and $appId -and $message.params.appId -eq $appId) {
                                $attached = $true
                                Write-Host "Flutter attached to $DeviceId. Press r for Hot Reload, R for Hot Restart, or d to detach."
                            }
                            if ($message.event -eq 'app.stop' -and $appId -and $message.params.appId -eq $appId) {
                                if ($pending -eq 'Detach') { Write-Host 'Detached from the Phone.' }
                                elseif ($attached) { Write-Host 'The Phone debug session ended.' }
                                return $attached
                            }
                        }
                        if ($pending -and $message.PSObject.Properties['id'] -and $message.id -eq 1) {
                            $result = $message.PSObject.Properties['result']
                            if ($pending -eq 'Detach' -and $result -and $result.Value -eq $true) {
                                Write-Host 'Detached. K-OKE is still running on the Phone.'
                                return $true
                            }
                            if ($pending -ne 'Detach' -and $result -and $result.Value -and $result.Value.code -eq 0) {
                                Write-Host "$pending completed."
                            } else {
                                Write-Warning "$pending failed. Check the Dart changes or reconnect."
                            }
                            $pending = $null
                        }
                    }
                }
            }
            if ($attached -and -not $pending) {
                $key = $null
                if ($inputStream) {
                    if (!$readKey) { $readKey = $inputStream.ReadAsync($keyByte, 0, 1) }
                    if ($readKey.IsCompleted) {
                        $bytesRead = $readKey.GetAwaiter().GetResult()
                        $key = if ($bytesRead -eq 0) { 'd' } else { [string][char]$keyByte[0] }
                        $readKey = $null
                    }
                } elseif ([Console]::KeyAvailable) {
                    $key = [string][Console]::ReadKey($true).KeyChar
                }
                switch -CaseSensitive ($key) {
                    'r' {
                        $pending = 'Hot Reload'
                        Send-FlutterRequest $process 1 'app.restart' @{ appId = $appId; fullRestart = $false; pause = $false }
                    }
                    'R' {
                        $pending = 'Hot Restart'
                        Send-FlutterRequest $process 1 'app.restart' @{ appId = $appId; fullRestart = $true; pause = $false }
                    }
                    'd' {
                        $pending = 'Detach'
                        Send-FlutterRequest $process 1 'app.detach' @{ appId = $appId }
                    }
                }
            }
            if (!$line.IsCompleted) { Start-Sleep -Milliseconds 50 }
        }
        return $false
    } finally {
        try {
            if (!$process.HasExited) {
                $process.StandardInput.Close()
                if (!$process.WaitForExit(1500)) { $process.Kill() }
            }
        } finally {
            $process.Dispose()
        }
    }
}

Write-Host 'Trying Flutter automatic device discovery (up to 20 seconds).'
if (!(Invoke-PhoneAttach $attachArgs 20)) {
    Write-Host 'Automatic attachment did not become ready. Looking up the current Phone Dart VM Service.'
    $debugUrl = Find-PhoneVmUrl
    Write-Host 'Connecting directly to the running Phone Debug app.'
    if (!(Invoke-PhoneAttach ($attachArgs + "--debug-url=$debugUrl") 45)) {
        throw 'Flutter could not attach to the current Phone process. Confirm the Debug app is still running and retry.'
    }
}
