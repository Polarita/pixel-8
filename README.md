# Vzdálené připojení ke Google Pixel 8 (LAN + Tailscale)

Kompletní sada skriptů a postupů pro vzdálené ovládání, terminál (SSH), ADB a přenos souborů ke **Google Pixel 8** přes **Tailscale** a lokální síť.

## Rychlý start (na PC)

1. Nainstaluj závislosti (`adb`, `scrcpy`):
   ```bash
   # Linux / macOS
   ./scripts/install-pc-deps.sh
   ```
   ```powershell
   # Windows (PowerShell)
   .\scripts\install-pc-deps.ps1
   ```
2. Vytvoř konfiguraci a doplň Tailscale IP svého Pixelu 8 (najdeš v aplikaci Tailscale nebo přes `tailscale status`):
   ```bash
   cp config.env.example config.env
   # uprav PIXEL_TAILSCALE_HOST (a volitelně PIXEL_LAN_HOST)
   ```
3. Ověř dostupnost:
   ```bash
   # Linux / macOS
   ./scripts/pixel-connect.sh status
   ```
   ```powershell
   # Windows (PowerShell) – podporuje i přepínač -Lan nebo -Usb
   .\scripts\pixel-connect.ps1 status
   .\scripts\pixel-connect.ps1 -Usb screen
   ```

---

## 1. Ovládání obrazovky (`scrcpy` + Wireless ADB)

1. Na Pixelu 8 zapni **Nastavení → Systém → Možnosti pro vývojáře → Bezdrátové ladění**.
2. Klepni na **Spárovat zařízení pomocí párovacího kódu** a na PC spusť:
   ```bash
   ./scripts/pixel-connect.sh pair
   ```
3. Připoj se na aktuální port zobrazený na obrazovce *Bezdrátové ladění*:
   ```bash
   ./scripts/pixel-connect.sh adb <aktuální-port>
   ```
4. *(Doporučeno)* Přepni ADB na stabilní port `5555` (platí do restartu telefonu):
   ```bash
   ./scripts/pixel-connect.sh tcpip
   ```
5. Spusť zrcadlení a kompletní ovládání obrazovky (včetně odemčení PINem, systémových dialogů a Google Play):
   ```bash
   # Přes Tailscale (optimalizovaný bitrate)
   ./scripts/pixel-connect.sh screen

   # Přes lokální LAN (vyšší kvalita)
   ./scripts/pixel-connect.sh --lan screen
   ```

### Vzdálená instalace aplikací a správa zařízení (ADB)
```bash
# Tichá instalace APK (nebo více split APK najednou) bez klikání na telefonu
./scripts/pixel-connect.sh install ./aplikace.apk

# Výpis nainstalovaných uživatelských aplikací (volitelně s filtrem)
./scripts/pixel-connect.sh apps
./scripts/pixel-connect.sh apps firefox

# Odinstalace aplikace
./scripts/pixel-connect.sh uninstall org.mozilla.firefox

# Probuzení obrazovky / restart telefonu
./scripts/pixel-connect.sh wake
./scripts/pixel-connect.sh reboot
```

> **Tip pro 100% spolehlivost i po restartu:** Pokud Pixel 8 necháš doma připojený USB kabelem k domácímu PC (ke kterému se připojuješ přes **Vzdálenou plochu Chrome**), ADB funguje trvale i bez opětovného zapínání Bezdrátového ladění po restartu.

---

## 2. Bezobslužné ovládání bez ADB (RustDesk)

1. Nainstaluj **RustDesk** z [GitHub Releases](https://github.com/rustdesk/rustdesk/releases) nebo F-Droidu na Pixel 8 i na PC.
2. Na Pixelu v RustDesku povol:
   - **Přímý přístup přes IP** (*Direct IP Access*)
   - Oprávnění **Usnadnění (Accessibility)**
3. Aby se na Androidu 14/15 nemusel ručně odklikávat dialog „Spustit nahrávání obrazovky“, jednorázově spusť přes připojené ADB:
   ```bash
   ./scripts/pixel-connect.sh rustdesk-unattended
   ```
4. Z PC se v RustDesku připoj přímo na Tailscale IP Pixelu.

---

## 3. Terminál a soubory (Termux + OpenSSH)

1. Na Pixelu 8 nainstaluj **Termux** z **F-Droidu** *(ne z Google Play)*.
2. Volitelně z F-Droidu nainstaluj i **Termux:Boot** pro automatické spuštění SSH po restartu telefonu.
3. V Termuxu spusť připravený skript [`scripts/termux-setup.sh`](scripts/termux-setup.sh):
   ```bash
   curl -fsSL https://raw.githubusercontent.com/Polarita/pixel-8/main/scripts/termux-setup.sh | bash
   ```
   *(Nebo jej zkopíruj na telefon a spusť `bash termux-setup.sh`.)*
4. Z PC se připoj přes SSH:
   ```bash
   ./scripts/pixel-connect.sh ssh
   ```
5. Pro přihlášení bez hesla nahraj svůj veřejný klíč:
   ```bash
   ssh-copy-id -p 8022 <tailscale-ip>
   ```

---

## 4. Přenos souborů (Taildrop / ADB)

```bash
# Odeslání souboru (použije Taildrop, při --lan použije ADB push)
./scripts/pixel-connect.sh push ./soubor.pdf

# Stažení souboru z telefonu přes ADB
./scripts/pixel-connect.sh pull /sdcard/Download/soubor.pdf .
```

## Přehled souborů

| Soubor | Účel |
| --- | --- |
| `config.env.example` | Šablona konfigurace (IP adresy, porty, bitrate) |
| `scripts/pixel-connect.sh` | Hlavní CLI nástroj pro Linux/macOS (`status`, `pair`, `adb`, `tcpip`, `screen`, `install`, `uninstall`, `apps`, `wake`, `reboot`, `ssh`, `push`, `pull`, `rustdesk-unattended`) |
| `scripts/pixel-connect.ps1` | Windows PowerShell verze (podporuje Tailscale, `-Lan` i `-Usb`) |
| `scripts/termux-setup.sh` | Jednorázové nastavení OpenSSH + `Termux:Boot` na Pixelu 8 |
| `scripts/install-pc-deps.sh` | Instalace `adb` a `scrcpy` na Linux/macOS |
| `scripts/install-pc-deps.ps1` | Instalace `adb` a `scrcpy` na Windows (`winget`) |
