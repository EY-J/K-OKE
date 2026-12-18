param([switch]$Release)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$appDir = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\mobile_app'))
if ($Release) {
    $required = @(
        'KOKE_MOBILE_RELEASE_STORE_FILE',
        'KOKE_MOBILE_RELEASE_STORE_PASSWORD',
        'KOKE_MOBILE_RELEASE_KEY_ALIAS',
        'KOKE_MOBILE_RELEASE_KEY_PASSWORD'
    )
    foreach ($name in $required) {
        if ([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($name))) {
            throw "Mobile release signing is incomplete. Set all KOKE_MOBILE_RELEASE_* environment variables."
        }
    }
}
$configPath = Join-Path $appDir '.env.youtube.json'
if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
    throw 'Missing mobile_app/.env.youtube.json. Create this Git-ignored file with a YOUTUBE_API_KEY JSON string before building.'
}

try {
    $config = Get-Content -LiteralPath $configPath -Raw -ErrorAction Stop |
        ConvertFrom-Json -ErrorAction Stop
} catch {
    throw 'The local YouTube build configuration is not valid JSON.'
}

if ($null -eq $config -or $null -eq $config.PSObject.Properties['YOUTUBE_API_KEY']) {
    throw 'The local YouTube build configuration needs a YOUTUBE_API_KEY JSON property.'
}
$key = $config.YOUTUBE_API_KEY
if ($key -isnot [string] -or
    [string]::IsNullOrWhiteSpace($key) -or
    $key -match '\s' -or
    $key -eq 'YOUR_KEY') {
    throw 'The local YouTube build configuration needs a nonempty YOUTUBE_API_KEY string without whitespace.'
}

$flutterDefines = @("--dart-define=YOUTUBE_API_KEY=$key")
$mode = if ($Release) { '--release' } else { '--debug' }
$artifact = if ($Release) { 'app-release.apk' } else { 'app-debug.apk' }

Push-Location -LiteralPath $appDir
try {
    # Gradle's Windows wrapper echoes reversible encoded dart-defines.
    # Suppress all child output so neither the key nor its encoding reaches logs.
    $previousErrorPreference = $ErrorActionPreference
    try {
        # Windows PowerShell can turn native stderr into terminating errors
        # even when output is redirected. Use the native exit code instead.
        $ErrorActionPreference = 'Continue'
        & flutter build apk $mode @flutterDefines *> $null
        $flutterExitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousErrorPreference
    }
    if ($flutterExitCode -ne 0) {
        throw 'Flutter APK build failed.'
    }
} finally {
    Pop-Location
}

Write-Output "Built mobile_app/build/app/outputs/flutter-apk/$artifact using the local YouTube configuration."
