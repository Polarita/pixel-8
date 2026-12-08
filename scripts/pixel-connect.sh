#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
CONFIG_FILE="${REPO_ROOT}/config.env"

if [[ -f "${CONFIG_FILE}" ]]; then
  # shellcheck disable=SC1090
  source "${CONFIG_FILE}"
fi

PIXEL_TAILSCALE_HOST="${PIXEL_TAILSCALE_HOST:-}"
PIXEL_LAN_HOST="${PIXEL_LAN_HOST:-}"
PIXEL_TAILDROP_NAME="${PIXEL_TAILDROP_NAME:-pixel-8}"
ADB_PORT="${ADB_PORT:-5555}"
SSH_PORT="${SSH_PORT:-8022}"
SSH_USER="${SSH_USER:-}"
SCRCPY_BITRATE_LAN="${SCRCPY_BITRATE_LAN:-12M}"
SCRCPY_BITRATE_TAILSCALE="${SCRCPY_BITRATE_TAILSCALE:-4M}"
SCRCPY_MAX_SIZE_TAILSCALE="${SCRCPY_MAX_SIZE_TAILSCALE:-1280}"

USE_LAN=false

die() {
  echo "Chyba: $*" >&2
  exit 1
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Chybí příkaz '$1'. Spusť ./scripts/install-pc-deps.sh nebo jej nainstaluj."
}

resolve_host() {
  if [[ "${USE_LAN}" == "true" ]]; then
    [[ -n "${PIXEL_LAN_HOST}" ]] || die "PIXEL_LAN_HOST není nastaven v config.env"
    echo "${PIXEL_LAN_HOST}"
    return
  fi

  if [[ -n "${PIXEL_TAILSCALE_HOST}" && "${PIXEL_TAILSCALE_HOST}" != "100.x.y.z" ]]; then
    echo "${PIXEL_TAILSCALE_HOST}"
    return
  fi

  if [[ -n "${PIXEL_LAN_HOST}" ]]; then
    echo "${PIXEL_LAN_HOST}"
    return
  fi

  die "Nastav PIXEL_TAILSCALE_HOST v config.env (zkopíruj config.env.example -> config.env)."
}

usage() {
  cat <<'EOF'
Použití: ./scripts/pixel-connect.sh [--lan] <příkaz> [argumenty]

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
  --lan                     Použije PIXEL_LAN_HOST místo Tailscale IP
EOF
}

cmd_status() {
  local host
  host="$(resolve_host)"
  echo "Cílový host: ${host}"

  if ping -c 1 -W 2 "${host}" >/dev/null 2>&1; then
    echo "  [OK] Ping odpovídá"
  else
    echo "  [!!] Ping neodpovídá (zkontroluj Tailscale / Wi-Fi)"
  fi

  if command -v nc >/dev/null 2>&1; then
    if nc -z -w 2 "${host}" "${ADB_PORT}" >/dev/null 2>&1; then
      echo "  [OK] ADB port ${ADB_PORT} je otevřený"
    else
      echo "  [--] ADB port ${ADB_PORT} není otevřený"
    fi

    if nc -z -w 2 "${host}" "${SSH_PORT}" >/dev/null 2>&1; then
      echo "  [OK] Termux SSH port ${SSH_PORT} je otevřený"
    else
      echo "  [--] Termux SSH port ${SSH_PORT} není otevřený"
    fi
  fi

  if command -v adb >/dev/null 2>&1; then
    echo "Aktivní ADB zařízení:"
    adb devices -l | sed 's/^/  /'
  fi
}

cmd_pair() {
  need_cmd adb
  local host port code
  host="$(resolve_host)"
  port="${1:-}"
  code="${2:-}"

  if [[ -z "${port}" ]]; then
    read -r -p "Zadej párovací port z Pixelu (Bezdrátové ladění): " port
  fi
  if [[ -z "${code}" ]]; then
    read -r -p "Zadej 6místný párovací kód: " code
  fi

  adb pair "${host}:${port}" "${code}"
}

cmd_adb() {
  need_cmd adb
  local host port
  host="$(resolve_host)"
  port="${1:-${ADB_PORT}}"
  adb connect "${host}:${port}"
}

cmd_tcpip() {
  need_cmd adb
  echo "Přepínám ADB na stabilní port ${ADB_PORT}..."
  adb tcpip "${ADB_PORT}"
  echo "Hotovo. Nyní se můžeš připojovat pomocí: ./scripts/pixel-connect.sh adb"
}

cmd_screen() {
  need_cmd adb
  need_cmd scrcpy
  local host target
  host="$(resolve_host)"
  target="${host}:${ADB_PORT}"

  adb connect "${target}" >/dev/null 2>&1 || true

  local args=("-s" "${target}" "--stay-awake")
  if [[ "${USE_LAN}" == "true" ]]; then
    args+=("-b" "${SCRCPY_BITRATE_LAN}")
  else
    args+=("-b" "${SCRCPY_BITRATE_TAILSCALE}" "--max-size" "${SCRCPY_MAX_SIZE_TAILSCALE}")
  fi

  exec scrcpy "${args[@]}" "$@"
}

cmd_ssh() {
  need_cmd ssh
  local host target
  host="$(resolve_host)"
  if [[ -n "${SSH_USER}" ]]; then
    target="${SSH_USER}@${host}"
  else
    target="${host}"
  fi
  exec ssh -p "${SSH_PORT}" "${target}" "$@"
}

cmd_push() {
  local src="${1:-}"
  local dst="${2:-/sdcard/Download/}"
  [[ -n "${src}" ]] || die "Zadej cestu k souboru: pixel-connect.sh push <soubor>"
  [[ -e "${src}" ]] || die "Soubor neexistuje: ${src}"

  if command -v tailscale >/dev/null 2>&1 && [[ "${USE_LAN}" == "false" ]]; then
    echo "Odesílám přes Taildrop do '${PIXEL_TAILDROP_NAME}'..."
    tailscale file cp "${src}" "${PIXEL_TAILDROP_NAME}:"
    return
  fi

  need_cmd adb
  local host
  host="$(resolve_host)"
  adb connect "${host}:${ADB_PORT}" >/dev/null
  adb -s "${host}:${ADB_PORT}" push "${src}" "${dst}"
}

cmd_pull() {
  need_cmd adb
  local remote="${1:-}"
  local local_dst="${2:-.}"
  [[ -n "${remote}" ]] || die "Zadej vzdálenou cestu: pixel-connect.sh pull <cesta-na-pixelu> [lokální-cesta]"

  local host
  host="$(resolve_host)"
  adb connect "${host}:${ADB_PORT}" >/dev/null
  adb -s "${host}:${ADB_PORT}" pull "${remote}" "${local_dst}"
}

cmd_rustdesk_unattended() {
  need_cmd adb
  local host target pkg
  host="$(resolve_host)"
  target="${host}:${ADB_PORT}"
  pkg="com.carriez.flutter_hbb"

  adb connect "${target}" >/dev/null
  echo "Uděluji oprávnění PROJECT_MEDIA a výjimku baterie pro RustDesk (${pkg})..."
  adb -s "${target}" shell appops set "${pkg}" PROJECT_MEDIA allow
  adb -s "${target}" shell dumpsys deviceidle whitelist +"${pkg}"
  echo "Hotovo. RustDesk by nyní neměl vyžadovat ruční potvrzení sdílení obrazovky."
}

cmd_install() {
  need_cmd adb
  [[ $# -ge 1 ]] || die "Zadej cestu k APK: pixel-connect.sh install <soubor.apk> [další-split.apk...]"
  for f in "$@"; do
    [[ -f "${f}" ]] || die "Soubor neexistuje: ${f}"
  done

  local host target
  host="$(resolve_host)"
  target="${host}:${ADB_PORT}"
  adb connect "${target}" >/dev/null

  if [[ $# -eq 1 ]]; then
    echo "Instaluji $1 na ${target}..."
    adb -s "${target}" install -r "$1"
  else
    echo "Instaluji split APK ($# souborů) na ${target}..."
    adb -s "${target}" install-multiple -r "$@"
  fi
}

cmd_uninstall() {
  need_cmd adb
  local pkg="${1:-}"
  [[ -n "${pkg}" ]] || die "Zadej název balíčku: pixel-connect.sh uninstall <com.example.app>"

  local host target
  host="$(resolve_host)"
  target="${host}:${ADB_PORT}"
  adb connect "${target}" >/dev/null
  adb -s "${target}" uninstall "${pkg}"
}

cmd_apps() {
  need_cmd adb
  local filter="${1:-}"
  local host target
  host="$(resolve_host)"
  target="${host}:${ADB_PORT}"
  adb connect "${target}" >/dev/null

  if [[ -n "${filter}" ]]; then
    adb -s "${target}" shell pm list packages -3 | sed 's/^package://' | grep -i "${filter}" || true
  else
    adb -s "${target}" shell pm list packages -3 | sed 's/^package://' | sort
  fi
}

cmd_wake() {
  need_cmd adb
  local host target
  host="$(resolve_host)"
  target="${host}:${ADB_PORT}"
  adb connect "${target}" >/dev/null
  adb -s "${target}" shell input keyevent KEYCODE_WAKEUP
}

cmd_reboot() {
  need_cmd adb
  local host target
  host="$(resolve_host)"
  target="${host}:${ADB_PORT}"
  adb connect "${target}" >/dev/null
  echo "Restartuji Pixel 8 (${target})..."
  adb -s "${target}" reboot
}

main() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --lan)
        USE_LAN=true
        shift
        ;;
      -h|--help|help)
        usage
        exit 0
        ;;
      *)
        break
        ;;
    esac
  done

  local cmd="${1:-help}"
  shift || true

  case "${cmd}" in
    status) cmd_status "$@" ;;
    pair) cmd_pair "$@" ;;
    adb) cmd_adb "$@" ;;
    tcpip) cmd_tcpip "$@" ;;
    screen) cmd_screen "$@" ;;
    install) cmd_install "$@" ;;
    uninstall) cmd_uninstall "$@" ;;
    apps) cmd_apps "$@" ;;
    wake) cmd_wake "$@" ;;
    reboot) cmd_reboot "$@" ;;
    ssh) cmd_ssh "$@" ;;
    push) cmd_push "$@" ;;
    pull) cmd_pull "$@" ;;
    rustdesk-unattended) cmd_rustdesk_unattended "$@" ;;
    help) usage ;;
    *)
      echo "Neznámý příkaz: ${cmd}" >&2
      usage
      exit 1
      ;;
  esac
}

main "$@"
