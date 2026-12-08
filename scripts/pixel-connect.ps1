<#
.SYNOPSIS
  Vzdálené připojení a ovládání Google Pixel 8 z Windows (Tailscale / LAN / USB).

.EXAMPLE
  .\scripts\pixel-connect.ps1 status
  .\scripts\pixel-connect.ps1 pair
  .\scripts\pixel-connect.ps1 screen
  .\scripts\pixel-connect.ps1 -Lan screen
  .\scripts\pixel-connect.ps1 -Usb screen
  .\scripts\pixel-connect.ps1 install .\aplikace.apk
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Command = "help",

    [switch]$Lan,
    [switch]$Usb,

    [Parameter(Position = 1, ValueFromRemainingArguments = $true)]
    [string[]]$ExtraArgs = @()
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir
$ConfigFile = Join-Path $RepoRoot "config.env"

$Config = @{
    PIXEL_TAILSCALE_HOST      = ""
    PIXEL_LAN_HOST            = ""
    PIXEL_TAILDROP_NAME       = "pixel-8"
    ADB_PORT                  = "5555"
    SSH_PORT                  = "8022"
    SSH_USER                  = ""
    SCRCPY_BITRATE_LAN        = "12M"
    SCRCPY_BITRATE_TAILSCALE  = "4M"
    SCRCPY_MAX_SIZE_TAILSCALE = "1280"
}

if (Test-Path $ConfigFile) {
    foreach ($line in Get-Content $ConfigFile) {
        $trimmed = $line.Trim()
        if ($trimmed -eq "" -or $trimmed.StartsWith("#")) { continue }
        $idx = $trimmed.IndexOf("=")
        if ($idx -gt 0) {
            $k = $trimmed.Substring(0, $idx).Trim()
            $v = $trimmed.Substring($idx + 1).Trim().Trim('"').Trim("'")
            if ($Config.ContainsKey($k)) {
                $Config[$k] = $v
            }
        }
    }
}

function Fail([string]$Message) {
    Write-Error $Message
    exit 1
}

function Require-Command([string]$Name) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        Fail "Chybí příkaz '$Name'. Spusť .\scripts\install-pc-deps.ps1 nebo jej nainstaluj."
    }
}

function Resolve-TargetHost {
    if ($Lan) {
        if (-not $Config.PIXEL_LAN_HOST) { Fail "PIXEL_LAN_HOST není nastaven v config.env." }
        return $Config.PIXEL_LAN_HOST
    }
    if ($Config.PIXEL_TAILSCALE_HOST -and $Config.PIXEL_TAILSCALE_HOST -ne "100.x.y.z") {
        return $Config.PIXEL_TAILSCALE_HOST
    }
    if ($Config.PIXEL_LAN_HOST) {
        return $Config.PIXEL_LAN_HOST
    }
    Fail "Nastav PIXEL_TAILSCALE_HOST v config.env (zkopíruj config.env.example -> config.env)."
}

function Get-AdbTargetArgs {
    if ($Usb) {
        return @("-d")
    }
    $targetHost = Resolve-TargetHost
    $target = "$targetHost`:$($Config.ADB_PORT)"
    & adb connect $target | Out-Null
    return @("-s", $target)
}

function Show-Usage {
    @"
Použití: .\scripts\pixel-connect.ps1 [-Lan | -Usb] <příkaz> [argumenty]

Příkazy:
  status                    Ověří dostupnost Pixelu (ping, ADB, SSH)
  pair [port] [kód]         Spáruje Bezdrátové ladění (Wireless ADB)
  adb [port]                Připojí ADB (výchozí port z config.env, typicky 5555)
  tcpip                     Přepne připojené ADB zařízení na stabilní port 5555
  screen [scrcpy-args...]   Spustí scrcpy (kompletní ovládání obrazovky)
  install <apk...>          Tichá instalace APK / split APK přes ADB
  uninstall <balíček>       Odinstaluje aplikaci podle názvu balíčku
  apps [filtr]              Vypíše nainstalované uživatelské aplikace
  wake                      Probudí obrazovku Pixelu
  reboot                    Restartuje Pixel 8
  ssh [ssh-args...]         Připojí se přes SSH do Termuxu na Pixelu
  push <soubor> [cíl]       Pošle soubor na Pixel (Taildrop, případně ADB push)
  pull <cesta> [lokální]    Stáhne soubor z Pixelu přes ADB
  rustdesk-unattended       Udělí RustDesku oprávnění PROJECT_MEDIA přes ADB
  help                      Zobrazí tuto nápovědu

Přepínače:
  -Lan                      Použije PIXEL_LAN_HOST místo Tailscale IP
  -Usb                      Použije Pixel 8 připojený přes USB kabel
"@
}

switch ($Command.ToLowerInvariant()) {
    "help" { Show-Usage }
    "-h"   { Show-Usage }
    "--help" { Show-Usage }

    "status" {
        if (-not $Usb) {
            $targetHost = Resolve-TargetHost
            Write-Host "Cílový host: $targetHost"
            if (Test-Connection -ComputerName $targetHost -Count 1 -Quiet -ErrorAction SilentlyContinue) {
                Write-Host "  [OK] Ping odpovídá"
            } else {
                Write-Host "  [!!] Ping neodpovídá (zkontroluj Tailscale / Wi-Fi)"
            }

            foreach ($item in @(
                @{ Name = "ADB"; Port = [int]$Config.ADB_PORT },
                @{ Name = "Termux SSH"; Port = [int]$Config.SSH_PORT }
            )) {
                $tnc = Test-NetConnection -ComputerName $targetHost -Port $item.Port -WarningAction SilentlyContinue
                if ($tnc.TcpTestSucceeded) {
                    Write-Host "  [OK] $($item.Name) port $($item.Port) je otevřený"
                } else {
                    Write-Host "  [--] $($item.Name) port $($item.Port) není otevřený"
                }
            }
        }
        if (Get-Command adb -ErrorAction SilentlyContinue) {
            Write-Host "Aktivní ADB zařízení:"
            & adb devices -l
        }
    }

    "pair" {
        Require-Command adb
        $targetHost = Resolve-TargetHost
        $port = if ($ExtraArgs.Count -ge 1) { $ExtraArgs[0] } else { Read-Host "Zadej párovací port z Pixelu (Bezdrátové ladění)" }
        $code = if ($ExtraArgs.Count -ge 2) { $ExtraArgs[1] } else { Read-Host "Zadej 6místný párovací kód" }
        & adb pair "$targetHost`:$port" $code
    }

    "adb" {
        Require-Command adb
        $targetHost = Resolve-TargetHost
        $port = if ($ExtraArgs.Count -ge 1) { $ExtraArgs[0] } else { $Config.ADB_PORT }
        & adb connect "$targetHost`:$port"
    }

    "tcpip" {
        Require-Command adb
        Write-Host "Přepínám ADB na stabilní port $($Config.ADB_PORT)..."
        if ($Usb) {
            & adb -d tcpip $Config.ADB_PORT
        } else {
            & adb tcpip $Config.ADB_PORT
        }
        Write-Host "Hotovo. Nyní se můžeš připojovat pomocí: .\scripts\pixel-connect.ps1 adb"
    }

    "screen" {
        Require-Command adb
        Require-Command scrcpy
        $scrcpyArgs = @("--stay-awake")
        if ($Usb) {
            $scrcpyArgs += @("-d", "-b", $Config.SCRCPY_BITRATE_LAN)
        } else {
            $targetHost = Resolve-TargetHost
            $target = "$targetHost`:$($Config.ADB_PORT)"
            & adb connect $target | Out-Null
            $scrcpyArgs += @("-s", $target)
            if ($Lan) {
                $scrcpyArgs += @("-b", $Config.SCRCPY_BITRATE_LAN)
            } else {
                $scrcpyArgs += @("-b", $Config.SCRCPY_BITRATE_TAILSCALE, "--max-size", $Config.SCRCPY_MAX_SIZE_TAILSCALE)
            }
        }
        & scrcpy @scrcpyArgs @ExtraArgs
    }

    "install" {
        Require-Command adb
        if ($ExtraArgs.Count -lt 1) { Fail "Zadej cestu k APK: .\scripts\pixel-connect.ps1 install .\aplikace.apk" }
        foreach ($f in $ExtraArgs) {
            if (-not (Test-Path $f -PathType Leaf)) { Fail "Soubor neexistuje: $f" }
        }
        $targetArgs = Get-AdbTargetArgs
        if ($ExtraArgs.Count -eq 1) {
            Write-Host "Instaluji $($ExtraArgs[0])..."
            & adb @targetArgs install -r $ExtraArgs[0]
        } else {
            Write-Host "Instaluji split APK ($($ExtraArgs.Count) souborů)..."
            & adb @targetArgs install-multiple -r @ExtraArgs
        }
    }

    "uninstall" {
        Require-Command adb
        if ($ExtraArgs.Count -lt 1) { Fail "Zadej název balíčku: .\scripts\pixel-connect.ps1 uninstall com.example.app" }
        $targetArgs = Get-AdbTargetArgs
        & adb @targetArgs uninstall $ExtraArgs[0]
    }

    "apps" {
        Require-Command adb
        $targetArgs = Get-AdbTargetArgs
        $pkgs = (& adb @targetArgs shell pm list packages -3) | ForEach-Object { $_ -replace '^package:', '' } | Sort-Object
        if ($ExtraArgs.Count -ge 1) {
            $filter = $ExtraArgs[0]
            $pkgs | Where-Object { $_ -match [regex]::Escape($filter) }
        } else {
            $pkgs
        }
    }

    "wake" {
        Require-Command adb
        $targetArgs = Get-AdbTargetArgs
        & adb @targetArgs shell input keyevent KEYCODE_WAKEUP
    }

    "reboot" {
        Require-Command adb
        $targetArgs = Get-AdbTargetArgs
        Write-Host "Restartuji Pixel 8..."
        & adb @targetArgs reboot
    }

    "ssh" {
        Require-Command ssh
        $targetHost = Resolve-TargetHost
        $dest = if ($Config.SSH_USER) { "$($Config.SSH_USER)@$targetHost" } else { $targetHost }
        & ssh -p $Config.SSH_PORT $dest @ExtraArgs
    }

    "push" {
        if ($ExtraArgs.Count -lt 1) { Fail "Zadej cestu k souboru: .\scripts\pixel-connect.ps1 push .\soubor.pdf" }
        $src = $ExtraArgs[0]
        $dst = if ($ExtraArgs.Count -ge 2) { $ExtraArgs[1] } else { "/sdcard/Download/" }
        if (-not (Test-Path $src)) { Fail "Soubor neexistuje: $src" }

        if (-not $Lan -and -not $Usb -and (Get-Command tailscale -ErrorAction SilentlyContinue)) {
            Write-Host "Odesílám přes Taildrop do '$($Config.PIXEL_TAILDROP_NAME)'..."
            & tailscale file cp $src "$($Config.PIXEL_TAILDROP_NAME):"
            break
        }
        Require-Command adb
        $targetArgs = Get-AdbTargetArgs
        & adb @targetArgs push $src $dst
    }

    "pull" {
        Require-Command adb
        if ($ExtraArgs.Count -lt 1) { Fail "Zadej vzdálenou cestu: .\scripts\pixel-connect.ps1 pull /sdcard/Download/soubor.pdf ." }
        $remote = $ExtraArgs[0]
        $localDst = if ($ExtraArgs.Count -ge 2) { $ExtraArgs[1] } else { "." }
        $targetArgs = Get-AdbTargetArgs
        & adb @targetArgs pull $remote $localDst
    }

    "rustdesk-unattended" {
        Require-Command adb
        $pkg = "com.carriez.flutter_hbb"
        $targetArgs = Get-AdbTargetArgs
        Write-Host "Uděluji oprávnění PROJECT_MEDIA a výjimku baterie pro RustDesk ($pkg)..."
        & adb @targetArgs shell appops set $pkg PROJECT_MEDIA allow
        & adb @targetArgs shell dumpsys deviceidle whitelist "+$pkg"
        Write-Host "Hotovo."
    }

    default {
        Write-Error "Neznámý příkaz: $Command"
        Show-Usage
        exit 1
    }
}
