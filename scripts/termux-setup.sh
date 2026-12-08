#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

echo "=== Nastavení Termux SSH serveru na Google Pixel 8 ==="

echo "[1/5] Aktualizace balíčků a instalace OpenSSH + rsync..."
pkg update -y
pkg upgrade -y
pkg install -y openssh rsync

echo "[2/5] Povolení přístupu k úložišti telefonu (potvrď dialog na obrazovce)..."
termux-setup-storage || true

echo "[3/5] Nastavení hesla pro SSH přihlášení..."
echo "Zadej nové heslo pro Termux uživatele ($(whoami)):"
passwd

echo "[4/5] Příprava ~/.ssh/authorized_keys a Termux:Boot autostartu..."
mkdir -p "${HOME}/.ssh"
chmod 700 "${HOME}/.ssh"
touch "${HOME}/.ssh/authorized_keys"
chmod 600 "${HOME}/.ssh/authorized_keys"

mkdir -p "${HOME}/.termux/boot"
cat > "${HOME}/.termux/boot/start-sshd.sh" <<'EOF'
#!/data/data/com.termux/files/usr/bin/sh
termux-wake-lock
sshd
EOF
chmod +x "${HOME}/.termux/boot/start-sshd.sh"

echo "[5/5] Spouštím wake-lock a sshd na portu 8022..."
termux-wake-lock || true
pkill sshd 2>/dev/null || true
sshd

echo ""
echo "Hotovo! SSH server běží na portu 8022."
echo "Uživatel: $(whoami)"
echo "Z PC se připoj pomocí:"
echo "  ssh -p 8022 <tailscale-ip-pixelu>"
echo ""
echo "Tip: Pro přihlášení bez hesla zkopíruj veřejný klíč z PC:"
echo "  ssh-copy-id -p 8022 <tailscale-ip-pixelu>"
echo "Pro automatický start po restartu telefonu nainstaluj z F-Droidu aplikaci 'Termux:Boot' a jednou ji otevři."
