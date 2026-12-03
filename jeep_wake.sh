#!/var/jb/bin/sh
# ============================================================================
# jeep_wake.sh — Car-START Wake Helper for Jailbroken iPad 7
# Target: iPadOS 18.x (palera1n Rootless) + Showcase + Share + ChargeLimiter
#
# Zero external dependencies (no awk required — pure POSIX /var/jb/bin/sh).
# Outputs a recommended screen brightness percentage (0-100) based on time of
# day so your Apple Shortcut can automatically apply Day / Night brightness.
# ============================================================================

export PATH="/var/jb/usr/local/bin:/var/jb/usr/sbin:/var/jb/usr/bin:/var/jb/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

STATE_DIR="/var/jb/var/tmp/jeep-power"
LOG_FILE="/var/jb/var/log/jeep_power.log"
WAKE_STAMP="$STATE_DIR/last_wake"
SLEEP_STAMP="$STATE_DIR/last_sleep"
PAUSE_FLAG="$STATE_DIR/paused"

# Customize your Day/Night brightness levels (%) and hours (24h format)
DAY_START_HOUR=6
NIGHT_START_HOUR=19
DAY_BRIGHTNESS=85
NIGHT_BRIGHTNESS=25

mkdir -p "$STATE_DIR" "$(dirname "$LOG_FILE")" 2>/dev/null

NOW_TS="$(date +%s)"
printf '%s\n' "$NOW_TS" > "$WAKE_STAMP" 2>/dev/null

log_msg() {
    printf '%s [WAKE]  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG_FILE" 2>/dev/null
}

# Auto-rearm Car OFF protection once the iPad is plugged back into the charger
if [ -f "$PAUSE_FLAG" ]; then
    rm -f "$PAUSE_FLAG" 2>/dev/null
    log_msg "Auto-rearmed Car OFF Auto-Sleep on charger reconnect."
fi

# Read battery % and temperature using pure POSIX sh (no awk needed)
BATT_PCT="?"
BATT_TEMP="?"
if command -v ioreg >/dev/null 2>&1; then
    RAW_TEMP=""
    TMP_IO="/tmp/jeep_wake_io.$$"
    if ioreg -rn AppleSmartBattery > "$TMP_IO" 2>/dev/null; then
        while IFS= read -r line; do
            case "$line" in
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

# Calculate standby battery drain since last sleep
DRAIN_INFO=""
if [ -f "$SLEEP_STAMP" ]; then
    read -r LAST_SLEEP_TS LAST_BATT < "$SLEEP_STAMP"
    if [ -n "$LAST_SLEEP_TS" ] && [ "$LAST_SLEEP_TS" -gt 0 ] 2>/dev/null; then
        ELAPSED_MIN=$(( (NOW_TS - LAST_SLEEP_TS) / 60 ))
        if [ "$BATT_PCT" != "?" ] && [ "$LAST_BATT" != "?" ] && [ -n "$LAST_BATT" ]; then
            DIFF=$(( LAST_BATT - BATT_PCT ))
            DRAIN_INFO=" (parked ${ELAPSED_MIN}m, drain=${DIFF}%)"
        else
            DRAIN_INFO=" (parked ${ELAPSED_MIN}m)"
        fi
    fi
fi

# Choose Day vs Night brightness
HOUR="$(date '+%H')"
HOUR="${HOUR#0}"
[ -z "$HOUR" ] && HOUR=0

if [ "$HOUR" -ge "$DAY_START_HOUR" ] && [ "$HOUR" -lt "$NIGHT_START_HOUR" ]; then
    TARGET_BRIGHTNESS="$DAY_BRIGHTNESS"
    MODE="DAY"
else
    TARGET_BRIGHTNESS="$NIGHT_BRIGHTNESS"
    MODE="NIGHT"
fi

log_msg "Jeep started (${MODE}, brightness=${TARGET_BRIGHTNESS}%). Battery=${BATT_PCT}% Temp=${BATT_TEMP}${DRAIN_INFO}"

# Trim log file to last 200 lines
if [ -f "$LOG_FILE" ]; then
    tail -n 200 "$LOG_FILE" > "${LOG_FILE}.tmp" 2>/dev/null && mv "${LOG_FILE}.tmp" "$LOG_FILE" 2>/dev/null
fi

echo "$TARGET_BRIGHTNESS"
exit 0
