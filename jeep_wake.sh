#!/var/jb/bin/sh
# ============================================================================
# jeep_wake.sh — Car-START Wake Helper for Jailbroken iPad 7
# Target: iPadOS 18.x (palera1n Rootless) + Showcase + Share + ChargeLimiter
#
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
printf '%s\n' "$NOW_TS" > "$WAKE_STAMP"

log_msg() {
    printf '%s [WAKE]  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG_FILE"
}

# Auto-rearm Car OFF protection once the iPad is plugged back into the charger
if [ -f "$PAUSE_FLAG" ]; then
    rm -f "$PAUSE_FLAG"
    log_msg "Auto-rearmed Car OFF Auto-Sleep on charger reconnect."
fi

# Read battery % and temperature if ioreg (iokittools) is installed
BATT_PCT="?"
BATT_TEMP="?"
if command -v ioreg >/dev/null 2>&1; then
    RAW="$(ioreg -rn AppleSmartBattery 2>/dev/null)"
    if [ -n "$RAW" ]; then
        BATT_PCT="$(printf '%s\n' "$RAW" | awk -F'= ' '/"CurrentCapacity"/{gsub(/[ \r]/,"",$2); print $2; exit}')"
        RAW_TEMP="$(printf '%s\n' "$RAW" | awk -F'= ' '/"Temperature"/{gsub(/[ \r]/,"",$2); print $2; exit}')"
        if [ -n "$RAW_TEMP" ] && [ "$RAW_TEMP" -gt 0 ] 2>/dev/null; then
            BATT_TEMP="$(awk -v t="$RAW_TEMP" 'BEGIN { printf "%.1fC", t/100 }')"
        fi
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
HOUR="$(date '+%H' | sed 's/^0//')"
[ -z "$HOUR" ] && HOUR=12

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

# Return just the numeric brightness so Shortcuts can plug it straight into
# "Set Brightness to [Shell Script Result]" (or ignore it if you prefer fixed brightness)
echo "$TARGET_BRIGHTNESS"
exit 0
