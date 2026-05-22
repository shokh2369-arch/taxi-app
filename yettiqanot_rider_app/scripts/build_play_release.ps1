# Builds a release Android App Bundle (.aab) for Google Play.
# Run from the Flutter project root, or invoke this script from anywhere.
$ErrorActionPreference = "Stop"

$projectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $projectRoot

$keyProps = Join-Path $projectRoot "android\key.properties"
if (-not (Test-Path $keyProps)) {
    Write-Warning "android/key.properties not found - the bundle will be signed with the DEBUG key."
    Write-Warning "Create a release keystore before uploading to Play Console:"
    Write-Warning "  .\scripts\create_upload_keystore.ps1"
    Write-Warning "  copy android\key.properties.example android\key.properties"
}

# Override API base for production if needed:
#   $env:YETTIQANOT_API_BASE = "https://your-api.example.com"
$apiBase = if ($env:YETTIQANOT_API_BASE) { $env:YETTIQANOT_API_BASE } else { "https://taxi-2r2j.onrender.com" }

Write-Host "Building app bundle (API: $apiBase) ..."
flutter pub get
dart run flutter_launcher_icons

flutter build appbundle --release `
    --dart-define=YETTIQANOT_API_BASE=$apiBase

$bundle = Join-Path $projectRoot "build\app\outputs\bundle\release\app-release.aab"
Write-Host ""
Write-Host "Upload this file in Play Console -> Release -> Production:"
Write-Host "  $bundle"
