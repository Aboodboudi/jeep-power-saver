#!/var/jb/bin/sh
# ============================================================================
# jeep_status.sh — Diagnostics & Log Viewer for Jeep Power Manager
# ============================================================================

export PATH="/var/jb/usr/local/bin:/var/jb/usr/sbin:/var/jb/usr/bin:/var/jb/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

LOG_FILE="/var/jb/var/log/jeep_power.log"

echo "=== Jeep iPad Power Status ==="
echo "Time: $(date '+%Y-%m-%d %H:%M:%S')"
if [ -f "/var/jb/var/tmp/jeep-power/paused" ]; then
    echo "Auto-Sleep Mode: PAUSED (safe to use without charger)"
else
    echo "Auto-Sleep Mode: ARMED (will save power when unplugged)"
fi

if command -v ioreg >/dev/null 2>&1; then
    RAW="$(ioreg -rn AppleSmartBattery 2>/dev/null)"
    EXT="$(printf '%s\n' "$RAW" | awk -F'= ' '/"ExternalConnected"/{gsub(/[ \r]/,"",$2); print $2; exit}')"
    CHG="$(printf '%s\n' "$RAW" | awk -F'= ' '/"IsCharging"/{gsub(/[ \r]/,"",$2); print $2; exit}')"
    PCT="$(printf '%s\n' "$RAW" | awk -F'= ' '/"CurrentCapacity"/{gsub(/[ \r]/,"",$2); print $2; exit}')"
    AMP="$(printf '%s\n' "$RAW" | awk -F'= ' '/"InstantAmperage"/{gsub(/[ \r]/,"",$2); print $2; exit}')"
    RTEMP="$(printf '%s\n' "$RAW" | awk -F'= ' '/"Temperature"/{gsub(/[ \r]/,"",$2); print $2; exit}')"
    TEMP="$(awk -v t="${RTEMP:-0}" 'BEGIN { printf "%.1fC", t/100 }')"
    echo "Battery: ${PCT}% | Temp: ${TEMP} | Current: ${AMP} mA"
    echo "ExternalConnected: ${EXT} | IsCharging: ${CHG}"
else
    echo "Battery hardware check: install 'iokittools' in Sileo for ExternalConnected/Temp support."
fi

echo ""
echo "=== Hotspot & CarPlay Services ==="
check_proc() {
    label="$1"
    pattern="$2"
    pids="$(ps -axo pid=,args= 2>/dev/null | awk -v pat="$pattern" '$0 ~ pat && $0 !~ /awk/ {print $1}' | tr '\n' ' ')"
    if [ -n "$pids" ]; then
        echo "  $label: RUNNING (pid: $pids)"
    else
        echo "  $label: STOPPED"
    fi
}

check_proc "Personal Hotspot (misd)" "(^|/)misd([[:space:]]|$)"
check_proc "Showcase (CarPlay)     " "Showcase"
check_proc "BTstack (BTdaemon)     " "BTdaemon"
check_proc "ChargeLimiter          " "ChargeLimiter"

if command -v ifconfig >/dev/null 2>&1; then
    for iface in ap1 bridge100; do
        info="$(ifconfig "$iface" 2>/dev/null)"
        if [ -z "$info" ]; then
            echo "  Interface $iface: not present"
        else
            case "$info" in
                *"<UP,"*|*",UP,"*|*",UP>"*) echo "  Interface $iface: UP (active)" ;;
                *) echo "  Interface $iface: DOWN" ;;
            esac
        fi
    done
else
    echo "  (Install 'network-cmds' in Sileo to inspect ap1/bridge100 interfaces)"
fi

echo ""
echo "=== Dry-Run: Hotspot & Apps jeep_sleep.sh Would Stop Right Now ==="
if [ -x /var/jb/usr/local/bin/jeep_sleep.sh ]; then
    /var/jb/usr/local/bin/jeep_sleep.sh --dry-run
else
    echo "(jeep_sleep.sh not installed yet)"
fi

echo ""
echo "=== Recent Power Log (Last 15 entries) ==="
if [ -f "$LOG_FILE" ]; then
    tail -n 15 "$LOG_FILE"
else
    echo "(No logs yet)"
fi
