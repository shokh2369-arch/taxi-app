# Creates android/upload-keystore.jks for Google Play upload signing.
# Run from the Flutter project root (folder with pubspec.yaml).
$ErrorActionPreference = "Stop"

$projectRoot = Split-Path -Parent $PSScriptRoot
$androidDir = Join-Path $projectRoot "android"
$keystore = Join-Path $androidDir "upload-keystore.jks"

if (Test-Path $keystore) {
    Write-Host "Keystore already exists: $keystore"
    Write-Host "Delete it first if you need a new one."
    exit 1
}

$keytool = Get-Command keytool -ErrorAction SilentlyContinue
if (-not $keytool) {
    Write-Error "keytool not found. Install JDK or Android Studio and add keytool to PATH."
}

Write-Host "Creating upload keystore at:"
Write-Host "  $keystore"
Write-Host ""
Write-Host "You will be prompted for keystore and key passwords."
Write-Host "Use the same values in android/key.properties (copy from key.properties.example)."
Write-Host ""

& keytool -genkeypair `
    -v `
    -keystore $keystore `
    -keyalg RSA `
    -keysize 2048 `
    -validity 10000 `
    -alias upload `
    -dname "CN=YettiQanot Rider, OU=Mobile, O=YettiQanot, L=Tashkent, ST=Tashkent, C=UZ"

Write-Host ""
Write-Host "Next:"
Write-Host "  1. Copy android/key.properties.example to android/key.properties"
Write-Host "  2. Fill storePassword, keyPassword, keyAlias=upload, storeFile=upload-keystore.jks"
Write-Host "  3. Back up upload-keystore.jks and passwords securely (Play updates require the same key)"
