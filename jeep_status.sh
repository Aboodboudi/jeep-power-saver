#!/var/jb/bin/sh
# ============================================================================
# jeep_status.sh — Diagnostics & Log Viewer for Jeep Power Saver
# Zero external dependencies (no awk required — pure POSIX /var/jb/bin/sh).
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
    EXT=""
    CHG=""
    PCT=""
    AMP=""
    RTEMP=""
    TMP_IO="/tmp/jeep_stat_io.$$"
    if ioreg -rn AppleSmartBattery > "$TMP_IO" 2>/dev/null; then
        while IFS= read -r line; do
            case "$line" in
                *'"ExternalConnected" ='*)
                    [ -z "$EXT" ] && EXT="$(printf '%s' "${line#*= }" | tr -d ' \r\t')"
                    ;;
                *'"IsCharging" ='*)
                    [ -z "$CHG" ] && CHG="$(printf '%s' "${line#*= }" | tr -d ' \r\t')"
                    ;;
                *'"CurrentCapacity" ='*)
                    [ -z "$PCT" ] && PCT="$(printf '%s' "${line#*= }" | tr -d ' \r\t')"
                    ;;
                *'"InstantAmperage" ='*)
                    [ -z "$AMP" ] && AMP="$(printf '%s' "${line#*= }" | tr -d ' \r\t')"
                    ;;
                *'"Temperature" ='*)
                    [ -z "$RTEMP" ] && RTEMP="$(printf '%s' "${line#*= }" | tr -d ' \r\t')"
                    ;;
            esac
        done < "$TMP_IO"
    fi
    rm -f "$TMP_IO" 2>/dev/null

    TEMP="?"
    if [ -n "$RTEMP" ] && [ "$RTEMP" -gt 0 ] 2>/dev/null; then
        TEMP="$(( RTEMP / 100 )).$(( (RTEMP % 100) / 10 ))C"
    fi
    echo "Battery: ${PCT:-?}% | Temp: ${TEMP} | Current: ${AMP:-?} mA"
    echo "ExternalConnected: ${EXT:-?} | IsCharging: ${CHG:-?}"
else
    echo "Battery hardware check: install 'iokittools' in Sileo for ExternalConnected/Temp support."
fi

echo ""
echo "=== Hotspot & CarPlay Services ==="
TMP_PS="/tmp/jeep_stat_ps.$$"
ps -axo pid=,args= > "$TMP_PS" 2>/dev/null

check_proc() {
    label="$1"
    match_type="$2"
    pids=""
    while read -r pid cmd; do
        [ -z "$pid" ] && continue
        matched=0
        case "$match_type" in
            misd)
                case "$cmd" in
                    misd|misd\ *|*/misd|*/misd\ *) matched=1 ;;
                esac
                ;;
            showcase)
                case "$cmd" in
                    *Showcase*) matched=1 ;;
                esac
                ;;
            carplay)
                case "$cmd" in
                    *"CarPlay Simulator"*|*--baa-broker*) matched=1 ;;
                esac
                ;;
            btdaemon)
                case "$cmd" in
                    *BTdaemon*) matched=1 ;;
                esac
                ;;
            chargelimiter)
                case "$cmd" in
                    *ChargeLimiter*) matched=1 ;;
                esac
                ;;
        esac
        if [ "$matched" -eq 1 ]; then
            pids="${pids}${pid} "
        fi
    done < "$TMP_PS"

    if [ -n "$pids" ]; then
        echo "  $label: RUNNING (pid: $pids)"
    else
        echo "  $label: STOPPED"
    fi
}

check_proc "Personal Hotspot (misd)" "misd"
check_proc "Showcase (CarPlay UI)  " "showcase"
check_proc "CarPlay Simulator      " "carplay"
check_proc "BTstack (BTdaemon)     " "btdaemon"
check_proc "ChargeLimiter          " "chargelimiter"
rm -f "$TMP_PS" 2>/dev/null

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
