param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Mobile', 'TV')]
    [string]$App,
    [Parameter(Mandatory = $true)]
    [ValidateSet('Initialize', 'Validate', 'Build')]
    [string]$Action
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# Paths and aliases are public configuration. Passwords are stored separately as
# Windows DPAPI-encrypted files under D:\KOKE_SIGNING, never in this repository.
$signingDirectory = 'D:\KOKE_SIGNING'
$repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$spec = if ($App -eq 'Mobile') {
    @{
        Store = Join-Path $signingDirectory 'koke-phone-release.jks'
        Alias = 'koke-phone'
        Prefix = 'KOKE_MOBILE_RELEASE'
        StoreSecret = Join-Path $signingDirectory 'koke-phone-store-password.dpapi'
        KeySecret = Join-Path $signingDirectory 'koke-phone-key-password.dpapi'
        GradleDirectory = Join-Path $repository 'mobile_app\android'
        BuildScript = Join-Path $repository 'tools\build-mobile-with-youtube.ps1'
    }
} else {
    @{
        Store = Join-Path $signingDirectory 'koke-tv-release.jks'
        Alias = 'koke-tv'
        Prefix = 'KOKE_TV_RELEASE'
        StoreSecret = Join-Path $signingDirectory 'koke-tv-store-password.dpapi'
        KeySecret = Join-Path $signingDirectory 'koke-tv-key-password.dpapi'
        GradleDirectory = Join-Path $repository 'tv_app'
        BuildScript = Join-Path $repository 'tools\build-tv-with-youtube.ps1'
    }
}

if (-not (Test-Path -LiteralPath $spec.Store -PathType Leaf)) {
    throw "$App release keystore is missing from D:\KOKE_SIGNING."
}
if ([IO.Path]::GetFullPath($spec.Store).StartsWith(
    $repository.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
    throw "$App release keystore must remain outside the repository."
}

if ($Action -eq 'Initialize') {
    if ((Test-Path -LiteralPath $spec.StoreSecret) -or
        (Test-Path -LiteralPath $spec.KeySecret)) {
        throw "$App password files already exist. No files were overwritten."
    }
    $storePassword = Read-Host -Prompt "$App keystore password" -AsSecureString
    $keyPassword = Read-Host -Prompt "$App signing key password" -AsSecureString
    if ($storePassword.Length -eq 0 -or $keyPassword.Length -eq 0) {
        throw 'Both signing passwords are required; no password files were written.'
    }
    $storeCiphertext = ConvertFrom-SecureString -SecureString $storePassword
    $keyCiphertext = ConvertFrom-SecureString -SecureString $keyPassword
    Set-Content -LiteralPath $spec.StoreSecret -Value $storeCiphertext -Encoding ASCII -NoNewline
    Set-Content -LiteralPath $spec.KeySecret -Value $keyCiphertext -Encoding ASCII -NoNewline
    Write-Output "$App passwords saved as Windows user-protected files in D:\KOKE_SIGNING."
    return
}

if (-not (Test-Path -LiteralPath $spec.StoreSecret -PathType Leaf) -or
    -not (Test-Path -LiteralPath $spec.KeySecret -PathType Leaf)) {
    throw "$App local signing passwords are missing. Run this script with -Action Initialize first."
}

function ConvertTo-PlaintextForProcess([Security.SecureString]$Secret) {
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secret)
    try {
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
    }
}

$environment = @{
    "$( $spec.Prefix )_STORE_FILE" = $spec.Store
    "$( $spec.Prefix )_KEY_ALIAS" = $spec.Alias
    "$( $spec.Prefix )_STORE_PASSWORD" = $null
    "$( $spec.Prefix )_KEY_PASSWORD" = $null
}
$previous = @{}
foreach ($name in $environment.Keys) {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}

try {
    $storeSecret = ConvertTo-SecureString -String (Get-Content -LiteralPath $spec.StoreSecret -Raw)
    $keySecret = ConvertTo-SecureString -String (Get-Content -LiteralPath $spec.KeySecret -Raw)
    $environment["$( $spec.Prefix )_STORE_PASSWORD"] = ConvertTo-PlaintextForProcess $storeSecret
    $environment["$( $spec.Prefix )_KEY_PASSWORD"] = ConvertTo-PlaintextForProcess $keySecret
    foreach ($name in $environment.Keys) {
        [Environment]::SetEnvironmentVariable($name, $environment[$name], 'Process')
    }

    Push-Location -LiteralPath $spec.GradleDirectory
    try {
        & .\gradlew.bat ':app:verifyReleaseSigning' '--quiet'
        if ($LASTEXITCODE -ne 0) {
            throw "$App release signing validation failed."
        }
    } finally {
        Pop-Location
    }
    Write-Output "$App release signing configuration validated."

    if ($Action -eq 'Build') {
        & $spec.BuildScript -Release
    }
} finally {
    foreach ($name in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process')
    }
    foreach ($name in @($environment.Keys)) {
        $environment[$name] = $null
    }
}
