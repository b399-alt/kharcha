param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*){2,}$')]
    [string]$ApplicationId,

    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[1-9][0-9]*$')]
    [string]$BuildNumber,

    [Parameter(Mandatory = $true)]
    [ValidatePattern('^https://')]
    [string]$ApiUrl,

    [Parameter(Mandatory = $true)]
    [ValidatePattern('^https://')]
    [string]$PrivacyPolicyUrl
)

$ErrorActionPreference = 'Stop'

foreach ($name in @(
    'KHARCHA_RELEASE_STORE_FILE',
    'KHARCHA_RELEASE_STORE_PASSWORD',
    'KHARCHA_RELEASE_KEY_ALIAS',
    'KHARCHA_RELEASE_KEY_PASSWORD'
)) {
    if ([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($name))) {
        throw "Missing required environment variable: $name"
    }
}

$storeFile = [Environment]::GetEnvironmentVariable('KHARCHA_RELEASE_STORE_FILE')
if (-not [System.IO.Path]::IsPathRooted($storeFile)) {
    throw 'KHARCHA_RELEASE_STORE_FILE must be an absolute path outside the repository.'
}

$absoluteStore = [System.IO.Path]::GetFullPath($storeFile)
$repositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if ($absoluteStore.StartsWith($repositoryRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw 'KHARCHA_RELEASE_STORE_FILE must point outside the repository.'
}
if (-not (Test-Path -LiteralPath $absoluteStore -PathType Leaf)) {
    throw 'KHARCHA_RELEASE_STORE_FILE does not exist.'
}

$env:KHARCHA_APPLICATION_ID = $ApplicationId
$apiDefine = "--dart-define=KHARCHA_API_URL=$ApiUrl"
$privacyDefine = "--dart-define=PRIVACY_POLICY_URL=$PrivacyPolicyUrl"

flutter build apk --release --build-name=1.0.0 --build-number=$BuildNumber $apiDefine $privacyDefine
if ($LASTEXITCODE -ne 0) { throw "APK build failed." }

flutter build appbundle --release --build-name=1.0.0 --build-number=$BuildNumber $apiDefine $privacyDefine
if ($LASTEXITCODE -ne 0) { throw "AAB build failed." }

Write-Host "Release artifacts:"
Write-Host (Resolve-Path 'build\app\outputs\flutter-apk\app-release.apk').Path
Write-Host (Resolve-Path 'build\app\outputs\bundle\release\app-release.aab').Path
