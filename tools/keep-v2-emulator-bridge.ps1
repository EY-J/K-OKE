param(
    [switch]$Once,
    [ValidateRange(2,60)][int]$IntervalSeconds = 5
)

$ErrorActionPreference = 'Stop'
$mutex = [Threading.Mutex]::new($false, 'Local\KokeV2EmulatorBridge')
if (-not $Once -and -not $mutex.WaitOne(0)) { return }
try {
    do {
        try {
            $devices = @(& adb devices -l)
            if ($LASTEXITCODE -ne 0) { throw 'ADB is unavailable.' }
            $serials = @($devices | Where-Object { $_ -match '^(emulator-\d+)\s+device(?:\s|$)' } |
                ForEach-Object { ($_ -split '\s+')[0] })
            $tvSerials = @()
            foreach ($serial in $serials) {
                $features = @(& adb -s $serial shell pm list features)
                if ($LASTEXITCODE -eq 0 -and ($features | Where-Object {
                    $_ -match '^feature:android\.(software\.leanback|hardware\.type\.television)$'
                })) { $tvSerials += $serial }
            }
            if ($tvSerials.Count -eq 1) {
                $tv = $tvSerials[0]
                $forwards = @(& adb forward --list)
                if ($LASTEXITCODE -ne 0) { throw 'ADB forwarding cannot be inspected.' }
                $existing = @($forwards | Where-Object { $_ -match '^\S+\s+tcp:18766\s+\S+$' })
                if ($existing.Count -eq 0) {
                    & adb -s $tv forward --no-rebind tcp:18766 tcp:8766 | Out-Null
                    if ($LASTEXITCODE -ne 0) { throw 'Could not restore V2 emulator forwarding.' }
                    Write-Host "V2 emulator bridge restored for $tv."
                } elseif ($existing.Count -ne 1 -or $existing[0] -ne "$tv tcp:18766 tcp:8766") {
                    Write-Warning 'Port 18766 is owned by another forward; leaving it untouched.'
                }
            } elseif ($tvSerials.Count -gt 1) {
                Write-Warning 'Multiple TV emulators found; leaving port 18766 untouched.'
            }
        } catch {
            if ($Once) { throw }
            # ADB may be restarting. Retry without changing application data.
        }
        if (-not $Once) { Start-Sleep -Seconds $IntervalSeconds }
    } while (-not $Once)
} finally {
    if (-not $Once) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}