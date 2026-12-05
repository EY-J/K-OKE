param(
    [Parameter(Mandatory = $true)][string]$TvSerial,
    [Parameter(Mandatory = $true)][string]$PhoneSerial
)

$ErrorActionPreference = 'Stop'

function Get-ForwardRows {
    $lines = @(& adb forward --list)
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect ADB forwarding.' }
    foreach ($line in $lines) {
        if ($line -match '^\s*(\S+)\s+(\S+)\s+(\S+)\s*$') {
            [pscustomobject]@{ Serial = $Matches[1]; Local = $Matches[2]; Remote = $Matches[3] }
        }
    }
}

$deviceLines = @(& adb devices -l)
if ($LASTEXITCODE -ne 0) { throw 'Could not inspect connected ADB devices.' }
$connected = @($deviceLines | Where-Object { $_ -match '^\S+\s+device(?:\s|$)' } |
    ForEach-Object { ($_ -split '\s+')[0] })
if ($TvSerial -notmatch '^emulator-\d+$' -or $PhoneSerial -notmatch '^emulator-\d+$' -or
    $TvSerial -eq $PhoneSerial -or $TvSerial -notin $connected -or $PhoneSerial -notin $connected) {
    throw 'Provide distinct connected TV and phone emulator serials from adb devices -l.'
}

$tvFeatures = @(& adb -s $TvSerial shell pm list features)
if ($LASTEXITCODE -ne 0) { throw 'Could not verify the selected TV emulator.' }
$phoneFeatures = @(& adb -s $PhoneSerial shell pm list features)
if ($LASTEXITCODE -ne 0) { throw 'Could not verify the selected phone emulator.' }
if (-not ($tvFeatures | Where-Object { $_ -match '^feature:android\.(software\.leanback|hardware\.type\.television)$' })) {
    throw 'Selected TV serial does not advertise Android TV features.'
}
if ($phoneFeatures | Where-Object { $_ -match '^feature:android\.(software\.leanback|hardware\.type\.television)$' }) {
    throw 'Selected phone serial advertises Android TV features.'
}

$rules = @(
    [pscustomobject]@{ Serial = $TvSerial; Local = 'tcp:18765'; Remote = 'tcp:8765'; Name = 'TV V1 WebSocket' },
    [pscustomobject]@{ Serial = $TvSerial; Local = 'tcp:18766'; Remote = 'tcp:8766'; Name = 'TV V2 WSS' },
    [pscustomobject]@{ Serial = $PhoneSerial; Local = 'tcp:19000'; Remote = 'tcp:9000'; Name = 'Phone HTTP' }
)

# Check all host ports before changing any mapping. Never steal another emulator's port.
$existing = @(Get-ForwardRows)
foreach ($rule in $rules) {
    $matches = @($existing | Where-Object { $_.Local -eq $rule.Local })
    if ($matches.Count -gt 0 -and ($matches.Count -ne 1 -or
        $matches[0].Serial -ne $rule.Serial -or $matches[0].Remote -ne $rule.Remote)) {
        throw "Host port $($rule.Local) is already forwarded elsewhere; no mappings were changed."
    }
}

foreach ($rule in $rules) {
    if (@($existing | Where-Object { $_.Local -eq $rule.Local }).Count -eq 0) {
        & adb -s $rule.Serial forward --no-rebind $rule.Local $rule.Remote
        if ($LASTEXITCODE -ne 0) { throw "Could not configure $($rule.Name) forwarding." }
    }
}

$verified = @(Get-ForwardRows)
foreach ($rule in $rules) {
    $matches = @($verified | Where-Object { $_.Local -eq $rule.Local -and
        $_.Serial -eq $rule.Serial -and $_.Remote -eq $rule.Remote })
    if ($matches.Count -ne 1) { throw "$($rule.Name) forwarding verification failed." }
    Write-Host "$($rule.Name): $($rule.Serial) $($rule.Local) -> $($rule.Remote) verified"
}
