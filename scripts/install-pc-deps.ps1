# Instalace ADB a scrcpy na Windows pomocí winget
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Write-Host "=== Instalace Windows závislostí (ADB + scrcpy) ==="

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Error "Chybí 'winget'. Nainstaluj App Installer z Microsoft Store nebo stáhni scrcpy ručně z https://github.com/Genymobile/scrcpy/releases (obsahuje i adb)."
    exit 1
}

# scrcpy z winget obvykle obsahuje i adb, pro jistotu doinstalujeme i Google Platform Tools
winget install --id Genymobile.scrcpy -e --accept-package-agreements --accept-source-agreements
winget install --id Google.PlatformTools -e --accept-package-agreements --accept-source-agreements

Write-Host ""
Write-Host "Hotovo! Otevři nové okno PowerShellu, aby se načetl PATH, a ověř pomocí:"
Write-Host "  adb version"
Write-Host "  scrcpy --version"
