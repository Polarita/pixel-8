#!/usr/bin/env bash
set -euo pipefail

echo "=== Instalace PC závislostí (adb, scrcpy) ==="

if command -v apt-get >/dev/null 2>&1; then
  sudo apt-get update
  sudo apt-get install -y android-tools-adb scrcpy netcat-openbsd
elif command -v brew >/dev/null 2>&1; then
  brew install android-platform-tools scrcpy
elif command -v pacman >/dev/null 2>&1; then
  sudo pacman -S --needed android-tools scrcpy openbsd-netcat
elif command -v dnf >/dev/null 2>&1; then
  sudo dnf install -y android-tools scrcpy nmap-ncat
else
  echo "Nepodporovaný správce balíčků. Nainstaluj ručně: adb (android-platform-tools) a scrcpy." >&2
  exit 1
fi

echo "Hotovo! Ověření verzí:"
adb version | head -n 1
scrcpy --version | head -n 1
