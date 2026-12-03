#!/var/jb/bin/sh
# ============================================================================
# jeep_sleep.sh — Car-OFF Hotspot Killer, Process Cleaner & Deep Standby
# Target: Jailbroken iPad 7 (iPadOS 18.x, palera1n Rootless)
#         with Showcase + Share + ChargeLimiter + Apple Shortcuts
#
# Zero external dependencies (no awk required — pure POSIX /var/jb/bin/sh).
# ============================================================================

export PATH="/var/jb/usr/local/bin:/var/jb/usr/sbin:/var/jb/usr/bin:/var/jb/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

STATE_DIR="/var/jb/var/tmp/jeep-power"
LOG_FILE="/var/jb/var/log/jeep_power.log"
WAKE_STAMP="$STATE_DIR/last_wake"
SLEEP_STAMP="$STATE_DIR/last_sleep"
PAUSE_FLAG="$STATE_DIR/paused"

SLEEP_DELAY=15
FORCE_MODE=0
DRY_RUN=0

while [ $# -gt 0 ]; do
    case "$1" in
        --delay)
            SLEEP_DELAY="$2"
            shift 2
            ;;
        --force)
            FORCE_MODE=1
            SLEEP_DELAY=0
            shift
            ;;
        --dry-run)
            DRY_RUN=1
            SLEEP_DELAY=0
            shift
            ;;
        *)
            shift
            ;;
    esac
done

mkdir -p "$STATE_DIR" "$(dirname "$LOG_FILE")" 2>/dev/null

log_msg() {
    printf '%s [SLEEP] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG_FILE" 2>/dev/null
}

# Pure POSIX sh battery reader (no awk needed)
read_battery_info() {
    EXT_CONN="unknown"
    IS_CHARGING="unknown"
    BATT_PCT="?"
    BATT_TEMP="?"

    if command -v ioreg >/dev/null 2>&1; then
        RAW_TEMP=""
        # Parse ioreg output line by line using POSIX shell builtins only
        TMP_IO="/tmp/jeep_sleep_io.$$"
        if ioreg -rn AppleSmartBattery > "$TMP_IO" 2>/dev/null; then
            while IFS= read -r line; do
                case "$line" in
                    *'"ExternalConnected" ='*)
                        val="${line#*= }"
                        val="$(printf '%s' "$val" | tr -d ' \r\t')"
                        [ "$EXT_CONN" = "unknown" ] && EXT_CONN="$val"
                        ;;
                    *'"IsCharging" ='*)
                        val="${line#*= }"
                        val="$(printf '%s' "$val" | tr -d ' \r\t')"
                        [ "$IS_CHARGING" = "unknown" ] && IS_CHARGING="$val"
                        ;;
                    *'"CurrentCapacity" ='*)
                        val="${line#*= }"
                        val="$(printf '%s' "$val" | tr -d ' \r\t')"
                        [ "$BATT_PCT" = "?" ] && BATT_PCT="$val"
                        ;;
                    *'"Temperature" ='*)
                        val="${line#*= }"
                        val="$(printf '%s' "$val" | tr -d ' \r\t')"
                        [ -z "$RAW_TEMP" ] && RAW_TEMP="$val"
                        ;;
                esac
            done < "$TMP_IO"
        fi
        rm -f "$TMP_IO" 2>/dev/null

        if [ -n "$RAW_TEMP" ] && [ "$RAW_TEMP" -gt 0 ] 2>/dev/null; then
            TEMP_WHOLE=$(( RAW_TEMP / 100 ))
            TEMP_TENTH=$(( (RAW_TEMP % 100) / 10 ))
            BATT_TEMP="${TEMP_WHOLE}.${TEMP_TENTH}C"
        fi
    fi
}

START_TS="$(date +%s)"

# 0. Check if user paused Car OFF Auto-Sleep (using iPad without charger)
if [ "$DRY_RUN" -eq 0 ] && [ "$FORCE_MODE" -eq 0 ] && [ -f "$PAUSE_FLAG" ]; then
    log_msg "Aborted: Car OFF Auto-Sleep is PAUSED by user."
    echo "ABORTED_PAUSED"
    exit 0
fi

if [ "$DRY_RUN" -eq 0 ]; then
    log_msg "Triggered (delay=${SLEEP_DELAY}s, force=${FORCE_MODE})"
fi

# 1. Grace period wait (handles quick engine restart / voltage dip)
if [ "$SLEEP_DELAY" -gt 0 ] 2>/dev/null; then
    sleep "$SLEEP_DELAY"
fi

# 1b. Re-check Pause flag in case user tapped the Pause icon during grace delay
if [ "$DRY_RUN" -eq 0 ] && [ "$FORCE_MODE" -eq 0 ] && [ -f "$PAUSE_FLAG" ]; then
    log_msg "Aborted: Car OFF Auto-Sleep was PAUSED during grace delay."
    echo "ABORTED_PAUSED"
    exit 0
fi

# 2. Abort if jeep_wake.sh ran during the grace delay
if [ "$DRY_RUN" -eq 0 ] && [ "$FORCE_MODE" -eq 0 ] && [ -f "$WAKE_STAMP" ]; then
    LAST_WAKE="$(cat "$WAKE_STAMP" 2>/dev/null)"
    if [ -n "$LAST_WAKE" ] && [ "$LAST_WAKE" -ge "$START_TS" ] 2>/dev/null; then
        log_msg "Aborted: Jeep woke up during grace delay."
        echo "ABORTED_RECONNECTED"
        exit 0
    fi
fi

# 3. ChargeLimiter safeguard:
#    If ChargeLimiter paused charging at 80% while the Jeep is STILL running,
#    ExternalConnected remains 'Yes' even though IsCharging is 'No'.
read_battery_info
if [ "$DRY_RUN" -eq 0 ] && [ "$FORCE_MODE" -eq 0 ] && [ "$EXT_CONN" = "Yes" ]; then
    log_msg "Aborted: External power still connected (ChargeLimiter pause?). Battery=${BATT_PCT}% Temp=${BATT_TEMP}"
    echo "ABORTED_STILL_PLUGGED_IN"
    exit 0
fi

# 4. Shut down Personal Hotspot (Apple MIS + Share tweak AP/bridge interfaces)
disable_hotspot() {
    # 4a. Bring down virtual Wi-Fi AP & tethering bridge interfaces (does NOT touch en0)
    if command -v ifconfig >/dev/null 2>&1; then
        for iface in ap1 bridge100 bridge0; do
            IF_INFO="$(ifconfig "$iface" 2>/dev/null)"
            if [ -n "$IF_INFO" ]; then
                case "$IF_INFO" in
                    *"<UP,"*|*",UP,"*|*",UP>"*)
                        if [ "$DRY_RUN" -eq 1 ]; then
                            echo "WOULD_DISABLE_IFACE iface=$iface (Hotspot AP/Bridge)"
                        else
                            ifconfig "$iface" down 2>/dev/null
                            log_msg "Hotspot interface brought down: $iface"
                        fi
                        ;;
                esac
            fi
        done
    fi

    # 4b. Stop Mobile Internet Sharing daemon (misd) & BTstack cleanly
    ps -axo pid=,comm= 2>/dev/null | while read -r pid comm; do
        [ -z "$pid" ] && continue
        case "$comm" in
            misd|*/misd)
                if [ "$DRY_RUN" -eq 1 ]; then
                    echo "WOULD_STOP_HOTSPOT daemon=com.apple.misd pid=$pid"
                else
                    launchctl stop com.apple.misd 2>/dev/null
                    kill -15 "$pid" 2>/dev/null
                    log_msg "Personal Hotspot stopped (com.apple.misd pid=$pid)"
                fi
                ;;
            *BTdaemon*)
                if [ "$DRY_RUN" -eq 1 ]; then
                    echo "WOULD_STOP_BTSTACK daemon=BTdaemon pid=$pid"
                else
                    launchctl stop ch.ringwald.BTstack 2>/dev/null
                    launchctl stop com.ringwald.BTstack 2>/dev/null
                    log_msg "Requested launchctl stop for BTstack (pid=$pid)"
                fi
                ;;
        esac
    done
}

disable_hotspot

# 5. Safely kill Showcase, CarPlay Simulator, BTdaemon, ALL user/stock/jailbreak
#    apps, and heavy WebKit renderers while NEVER touching critical system daemons,
#    SSH, Shortcuts, or ChargeLimiter.
is_protected() {
    case "$1" in
        *ChargeLimiter*|*aldente*|*Shortcuts*|*BackgroundShortcutRunner*|*Workflow*|*sshd*|*dropbear*|*SpringBoard*|*backboardd*|*launchd*|*palera1n*|*ElleKit*|*jeep_sleep*|*jeep_wake*|*jeep_status*|*jeep-power*|*PreBoard*|*Setup.app*|*InCallService*|*CheckerBoard*|*CoreAuthUI*|*ScreenTimeUnlock*|*Diagnostics.app*)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

is_target_app() {
    case "$1" in
        # Showcase + its spawned CarPlay Simulator & BAA broker processes
        *Showcase*|*"CarPlay Simulator"*|*--baa-broker*|*BTdaemon*)
            return 0
            ;;
        # All App Store & sideloaded user apps + their extensions
        */var/containers/Bundle/Application/*)
            return 0
            ;;
        # All rootless jailbreak apps (including resolved /private/preboot/.../procursus/Applications/)
        */var/jb/Applications/*.app/*|*/procursus/Applications/*.app/*)
            return 0
            ;;
        # All stock Apple GUI apps (Safari, Maps, Music, Photos, Mail, Settings, etc.)
        */Applications/*.app/*|*/System/Applications/*.app/*)
            return 0
            ;;
        # Runaway WebKit web/GPU renderers
        *WebKit.WebContent*|*WebKit.GPU*)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

get_short_name() {
    # Handle process names with spaces like "CarPlay Simulator --name ..."
    case "$1" in
        "CarPlay Simulator"*)
            printf '%s' "CarPlay Simulator"
            ;;
        *)
            first="${1%% *}"
            printf '%s' "${first##*/}"
            ;;
    esac
}

MY_PID="$$"
COUNT_FILE="$STATE_DIR/kill_count.$$"
rm -f "$COUNT_FILE" 2>/dev/null

# Pass 1: Polite SIGTERM so apps save state cleanly (pure POSIX read — no awk!)
ps -axo pid=,args= 2>/dev/null | while read -r pid cmd; do
    [ -z "$pid" ] && continue
    [ "$pid" = "$MY_PID" ] && continue
    case "$pid" in
        *[!0-9]*) continue ;;
    esac
    [ "$pid" -le 1 ] 2>/dev/null && continue

    if is_protected "$cmd"; then
        continue
    fi

    if is_target_app "$cmd"; then
        short_name="$(get_short_name "$cmd")"
        if [ "$DRY_RUN" -eq 1 ]; then
            echo "WOULD_KILL pid=$pid name=$short_name"
        else
            if kill -15 "$pid" 2>/dev/null; then
                echo "1" >> "$COUNT_FILE"
                log_msg "SIGTERM sent to pid=$pid ($short_name)"
            fi
        fi
    fi
done

if [ "$DRY_RUN" -eq 0 ]; then
    sleep 2

    # Pass 2: Force SIGKILL on any target app that ignored SIGTERM
    ps -axo pid=,args= 2>/dev/null | while read -r pid cmd; do
        [ -z "$pid" ] && continue
        [ "$pid" = "$MY_PID" ] && continue
        case "$pid" in
            *[!0-9]*) continue ;;
        esac
        [ "$pid" -le 1 ] 2>/dev/null && continue

        if is_protected "$cmd"; then
            continue
        fi

        if is_target_app "$cmd"; then
            short_name="$(get_short_name "$cmd")"
            if kill -9 "$pid" 2>/dev/null; then
                log_msg "SIGKILL sent to stubborn pid=$pid ($short_name)"
            fi
        fi
    done

    # Re-verify hotspot interfaces stay down after Showcase/CarPlay exit
    if command -v ifconfig >/dev/null 2>&1; then
        for iface in ap1 bridge100; do
            ifconfig "$iface" down 2>/dev/null
        done
    fi

    KILLED_COUNT=0
    if [ -f "$COUNT_FILE" ]; then
        KILLED_COUNT="$(wc -l < "$COUNT_FILE" | tr -d ' \t')"
        rm -f "$COUNT_FILE" 2>/dev/null
    fi

    # Save sleep snapshot for standby drain tracking
    printf '%s %s\n' "$(date +%s)" "$BATT_PCT" > "$SLEEP_STAMP" 2>/dev/null
    log_msg "Sleep cleanup done (stopped ${KILLED_COUNT} processes + Hotspot). Battery=${BATT_PCT}% Temp=${BATT_TEMP}"

    # Trim log file to last 200 lines so it never grows large
    if [ -f "$LOG_FILE" ]; then
        tail -n 200 "$LOG_FILE" > "${LOG_FILE}.tmp" 2>/dev/null && mv "${LOG_FILE}.tmp" "$LOG_FILE" 2>/dev/null
    fi
fi

echo "SLEEP_OK"
exit 0
