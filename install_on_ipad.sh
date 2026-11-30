#!/var/jb/bin/sh
# ============================================================================
# install_on_ipad.sh — Manual Installer for Jeep Power Saver (Rootless palera1n)
# Note: For easiest installation, open com.jeep.powersaver_*_iphoneos-arm64.deb
#       directly in Sileo instead!
# ============================================================================

export PATH="/var/jb/usr/local/bin:/var/jb/usr/sbin:/var/jb/usr/bin:/var/jb/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
BIN_DIR="/var/jb/usr/local/bin"
LOG_DIR="/var/jb/var/log"
TMP_DIR="/var/jb/var/tmp/jeep-power"
SSHD_CONF="/var/jb/etc/ssh/sshd_config"

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: Please run as root (e.g. sudo /var/jb/bin/sh $0)"
    exit 1
fi

echo "[1/4] Creating rootless directories..."
mkdir -p "$BIN_DIR" "$LOG_DIR" "$TMP_DIR"

echo "[2/4] Installing scripts to $BIN_DIR..."
for f in jeep-power jeep_sleep.sh jeep_wake.sh jeep_status.sh; do
    if [ ! -f "$SCRIPT_DIR/$f" ]; then
        echo "ERROR: Missing $SCRIPT_DIR/$f"
        exit 1
    fi
    tr -d '\r' < "$SCRIPT_DIR/$f" > "$BIN_DIR/$f"
    chmod 755 "$BIN_DIR/$f"
done

echo "[3/4] Configuring OpenSSH local loopback (Port 2222) for Apple Shortcuts..."
if [ -f "$SSHD_CONF" ]; then
    if ! grep -q '^Port 2222' "$SSHD_CONF"; then
        BACKUP="${SSHD_CONF}.bak.$(date +%s)"
        cp "$SSHD_CONF" "$BACKUP"

        # Prepend Port directives at top so they are never inside a Match block,
        # and keep Port 22 active if no explicit Port line exists yet.
        TMP_CONF="${SSHD_CONF}.jeep.tmp"
        {
            echo "# Added by Jeep Power Saver (ports must appear before Match blocks)"
            if ! grep -Eq '^[[:space:]]*Port[[:space:]]+' "$SSHD_CONF"; then
                echo "Port 22"
            fi
            echo "Port 2222"
            echo ""
            cat "$SSHD_CONF"
            if ! grep -q '# Jeep Power Saver loopback' "$SSHD_CONF"; then
                echo ""
                echo "# Jeep Power Saver loopback for Apple Shortcuts"
                echo "Match Address 127.0.0.1"
                echo "    PermitRootLogin yes"
                echo "    PasswordAuthentication yes"
            fi
        } > "$TMP_CONF"
        mv "$TMP_CONF" "$SSHD_CONF"

        if command -v sshd >/dev/null 2>&1 && ! sshd -t -f "$SSHD_CONF" 2>/dev/null; then
            echo "   -> WARNING: sshd config test failed, restoring backup $BACKUP"
            cp "$BACKUP" "$SSHD_CONF"
        else
            echo "   -> Configured Port 2222 + 127.0.0.1 loopback in $SSHD_CONF"
            launchctl kickstart -k system/com.openssh.sshd 2>/dev/null || killall -HUP sshd 2>/dev/null || true
        fi
    else
        echo "   -> Port 2222 already configured in $SSHD_CONF"
    fi
else
    echo "   -> WARNING: $SSHD_CONF not found. Install 'openssh-server' in Sileo first!"
fi

echo "[4/4] Running status check..."
"$BIN_DIR/jeep-power" status

echo ""
echo "DONE! Program installed in $BIN_DIR"
echo "Test manually with:"
echo "  /var/jb/usr/local/bin/jeep-power status"
echo "  /var/jb/usr/local/bin/jeep-power sleep --dry-run"
