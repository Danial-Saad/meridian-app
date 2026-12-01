# Builds the release APK(s) or the Play Store bundle and copies them to dist\
#
# Usage (from the project root, in PowerShell):
#   .\build_release.ps1              # small per-phone APKs (recommended)
#   .\build_release.ps1 -Universal   # one big APK that runs everywhere
#   .\build_release.ps1 -Bundle       # dist\Meridian.aab, the file Google Play wants
#
# If PowerShell refuses to run scripts, run it once like this instead:
#   powershell -ExecutionPolicy Bypass -File .\build_release.ps1
#
# Default output:
#   dist\Meridian.apk        64-bit phones (almost every phone from ~2017 on)
#   dist\Meridian-32bit.apk  older 32-bit phones
# Each is roughly half the size of the universal APK, because it carries
# the native code for one CPU type instead of all of them.
#
# NOTE for updates: Flutter gives each CPU type its own versionCode, so a
# phone that has a split build installed can be updated by another split
# build or by a newer version, but cannot be "downgraded" to the universal
# build of the same version. Stick with one style per release.

param([switch]$Universal, [switch]$Bundle)

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

if ($Bundle) {
    # Google Play takes an Android App Bundle, not an APK. Needs
    # android\key.properties (see android\key.properties.example) so the
    # bundle is signed with the upload key.
    if (-not (Test-Path (Join-Path $PSScriptRoot 'android\key.properties'))) {
        Write-Host "android\key.properties not found - the bundle would be signed with the DEBUG key and Play would reject it." -ForegroundColor Red
        exit 1
    }
    flutter build appbundle --release
} elseif ($Universal) {
    flutter build apk --release
} else {
    flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
}
if ($LASTEXITCODE -ne 0) {
    Write-Host "Build failed - nothing was copied." -ForegroundColor Red
    exit $LASTEXITCODE
}

if ($Bundle) {
    $aab = Join-Path $PSScriptRoot 'build\app\outputs\bundle\release\app-release.aab'
    if (-not (Test-Path $aab)) {
        Write-Host "Build finished but $aab was not found." -ForegroundColor Red
        exit 1
    }
    $dist = Join-Path $PSScriptRoot 'dist'
    New-Item -ItemType Directory -Force -Path $dist | Out-Null
    $target = Join-Path $dist 'Meridian.aab'
    Copy-Item $aab $target -Force
    $mb = [math]::Round((Get-Item $target).Length / 1MB, 1)
    Write-Host "Done: $target ($mb MB)" -ForegroundColor Green
    exit 0
}

$outDir = Join-Path $PSScriptRoot 'build\app\outputs\flutter-apk'
if ($Universal) {
    $files = @(@{ Src = 'app-release.apk'; Dst = 'Meridian.apk' })
} else {
    $files = @(
        @{ Src = 'app-arm64-v8a-release.apk';   Dst = 'Meridian.apk' },
        @{ Src = 'app-armeabi-v7a-release.apk';  Dst = 'Meridian-32bit.apk' }
    )
}

$dist = Join-Path $PSScriptRoot 'dist'
New-Item -ItemType Directory -Force -Path $dist | Out-Null
# Clear APKs from earlier builds so old and new are never mixed in dist\.
Remove-Item (Join-Path $dist 'Meridian*.apk') -ErrorAction SilentlyContinue

foreach ($f in $files) {
    $built = Join-Path $outDir $f.Src
    if (-not (Test-Path $built)) {
        Write-Host "Build finished but $built was not found." -ForegroundColor Red
        exit 1
    }
    $target = Join-Path $dist $f.Dst
    Copy-Item $built $target -Force
    $mb = [math]::Round((Get-Item $target).Length / 1MB, 1)
    Write-Host "Done: $target ($mb MB)" -ForegroundColor Green
}
