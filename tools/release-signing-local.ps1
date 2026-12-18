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

# Windows DPAPI-encrypted password files and keystores stay outside the checkout.
$signingDirectory = [Environment]::GetEnvironmentVariable('KOKE_SIGNING_DIR')
if ([string]::IsNullOrWhiteSpace($signingDirectory)) {
    $signingDirectory = Join-Path $env:LOCALAPPDATA 'KOKE\Signing'
}
$signingDirectory = [IO.Path]::GetFullPath($signingDirectory)
$repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$spec = if ($App -eq 'Mobile') {
    @{
        Store = Join-Path $signingDirectory 'koke-phone-release.jks'
        Alias = 'koke-phone'
        CertificateSha256 = '54C4C16A15E022F0AD6AB16B212163BAD578A0A18AFAC80B64E8A2B23BCB0922'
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
        CertificateSha256 = '9BA760F40F9E4000837E030E5094A160C7D01BF2550D478CD1FA93B65890FCF1'
        Prefix = 'KOKE_TV_RELEASE'
        StoreSecret = Join-Path $signingDirectory 'koke-tv-store-password.dpapi'
        KeySecret = Join-Path $signingDirectory 'koke-tv-key-password.dpapi'
        GradleDirectory = Join-Path $repository 'tv_app'
        BuildScript = Join-Path $repository 'tools\build-tv-with-youtube.ps1'
    }
}

if (-not (Test-Path -LiteralPath $spec.Store -PathType Leaf)) {
    throw "$App release keystore is missing from $signingDirectory."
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
    Write-Output "$App passwords saved as Windows user-protected files in $signingDirectory."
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

function Confirm-ReleaseCertificate {
    $keytool = if ($env:JAVA_HOME) {
        Join-Path $env:JAVA_HOME 'bin\keytool.exe'
    } else {
        (Get-Command keytool.exe -ErrorAction Stop).Source
    }
    $storePasswordVariable = "$($spec.Prefix)_STORE_PASSWORD"
    # Windows PowerShell treats native stderr as an error record. keytool emits
    # a JKS format notice there even after it successfully exports a certificate.
    $oldPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $pem = & $keytool -exportcert -rfc -storetype JKS -keystore $spec.Store `
            -alias $spec.Alias '-storepass:env' $storePasswordVariable 2>$null
        $keytoolExit = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $oldPreference
    }
    if ($keytoolExit -ne 0) {
        throw "$App release certificate could not be read from the configured alias."
    }
    $match = [regex]::Match(($pem -join "`n"),
        '-----BEGIN CERTIFICATE-----\s*([A-Za-z0-9+/=\s]+?)-----END CERTIFICATE-----')
    if (-not $match.Success) {
        throw "$App release certificate could not be decoded."
    }
    $certificate = [Convert]::FromBase64String($match.Groups[1].Value)
    $sha256 = [Security.Cryptography.SHA256]::Create()
    try {
        $fingerprint = [BitConverter]::ToString($sha256.ComputeHash($certificate)).Replace('-', '')
    } finally {
        $sha256.Dispose()
    }
    if ($fingerprint -ne $spec.CertificateSha256) {
        throw "$App release certificate does not match the trusted release identity."
    }
    Write-Output "$App release certificate matches the trusted release identity."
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
    Confirm-ReleaseCertificate

    Push-Location -LiteralPath $spec.GradleDirectory
    try {
        & .\gradlew.bat ':app:verifyReleaseSigning' '--quiet' '--no-daemon'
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
