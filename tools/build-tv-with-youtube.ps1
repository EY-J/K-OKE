param([switch]$EnableV2TestWrites, [switch]$Release)

$ErrorActionPreference = 'Stop'
$repository = Split-Path -Parent $PSScriptRoot
$tvDirectory = Join-Path $repository 'tv_app'
if ($Release) {
    if ($EnableV2TestWrites) {
        throw 'TV debug shared writes cannot be enabled in a release build.'
    }
    $required = @(
        'KOKE_TV_RELEASE_STORE_FILE',
        'KOKE_TV_RELEASE_STORE_PASSWORD',
        'KOKE_TV_RELEASE_KEY_ALIAS',
        'KOKE_TV_RELEASE_KEY_PASSWORD'
    )
    foreach ($name in $required) {
        if ([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($name))) {
            throw 'TV release signing is incomplete. Set all KOKE_TV_RELEASE_* environment variables.'
        }
    }
}
$secretPath = Join-Path $tvDirectory '.env.youtube-tv.txt'

if (-not (Test-Path -LiteralPath $secretPath -PathType Leaf)) {
    throw 'Missing Git-ignored tv_app/.env.youtube-tv.txt containing the TV-restricted YouTube Data API key.'
}

$tvApiKey = (Get-Content -LiteralPath $secretPath -Raw).Trim()
if ($tvApiKey -cnotmatch '^[A-Za-z0-9_-]{30,60}$') {
    throw 'The TV YouTube API key is missing or has an invalid format.'
}

$previousTvApiKey = $env:YOUTUBE_TV_API_KEY
Push-Location $tvDirectory
try {
    $env:YOUTUBE_TV_API_KEY = $tvApiKey
    $gradleArgs = @(if ($Release) { ':app:assembleRelease' } else { ':app:assembleDebug' }) + @('--quiet')
    if ($EnableV2TestWrites) { $gradleArgs += '-Pkoke.v2DebugSharedWrites=true' }
    & .\gradlew.bat @gradleArgs
    if ($LASTEXITCODE -ne 0) { throw 'TV build failed.' }
} finally {
    if ($null -eq $previousTvApiKey) {
        Remove-Item Env:YOUTUBE_TV_API_KEY -ErrorAction SilentlyContinue
    } else {
        $env:YOUTUBE_TV_API_KEY = $previousTvApiKey
    }
    Pop-Location
    $tvApiKey = $null
}
