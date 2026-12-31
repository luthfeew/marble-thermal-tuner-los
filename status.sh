#!/system/bin/sh
# Marble Thermal Tuner (LineageOS) - JSON telemetry for the WebUI
# Prints one line of JSON.

case "$0" in
  */*) SCRIPT_DIR="${0%/*}" ;;
  *) SCRIPT_DIR="$(pwd)" ;;
esac
. "$SCRIPT_DIR/common.sh"

PROFILE=$(read_saved_profile)
MODE=$(profile_mode "$PROFILE")
TEMP=$(profile_temp "$PROFILE")

SCONFIG=$(sanitize_int "$(cat /sys/class/thermal/thermal_message/sconfig 2>/dev/null | tr -d '\r\n')")
BOARD_MC=$(sanitize_int "$(cat /sys/class/thermal/thermal_message/board_sensor_temp 2>/dev/null | tr -d '\r\n')")
BAT_DC=$(sanitize_int "$(cat /sys/class/power_supply/battery/temp 2>/dev/null | tr -d '\r\n')")

CPU_MAX=0
for z in /sys/class/thermal/thermal_zone*; do
  t=$(cat "$z/type" 2>/dev/null)
  case "$t" in
    cpuss-*|cpu-1-*)
      v=$(sanitize_int "$(cat "$z/temp" 2>/dev/null | tr -d '\r\n')")
      if [ "$v" -gt "$CPU_MAX" ] 2>/dev/null; then
        CPU_MAX=$v
      fi
      ;;
  esac
done

CPU4_KHZ=$(sanitize_int "$(cat /sys/devices/system/cpu/cpu4/cpufreq/scaling_max_freq 2>/dev/null | tr -d '\r\n')")
CPU7_KHZ=$(sanitize_int "$(cat /sys/devices/system/cpu/cpu7/cpufreq/scaling_max_freq 2>/dev/null | tr -d '\r\n')")

PID=$(thermal_pid)
OVERRIDE=$(override_count)

if [ "$PROFILE" = "stock" ]; then
  MATCHED=$((7 - OVERRIDE))
  [ "$MATCHED" -lt 0 ] && MATCHED=0
else
  MATCHED=$(matched_count "$PROFILE")
fi

if [ "$MATCHED" -eq 7 ] && [ -n "$PID" ]; then
  ACTIVE=true
else
  ACTIVE=false
fi

printf '{"profile":"%s","mode":"%s","temp":%s,"sconfig":"%s","board_mc":%s,"bat_dc":%s,"cpu_mc":%s,"cpu4_khz":%s,"cpu7_khz":%s,"pid":"%s","override_count":%s,"matched":%s,"active":%s}\n' \
  "$PROFILE" \
  "$MODE" \
  "$TEMP" \
  "$SCONFIG" \
  "$BOARD_MC" \
  "$BAT_DC" \
  "$CPU_MAX" \
  "$CPU4_KHZ" \
  "$CPU7_KHZ" \
  "$PID" \
  "$OVERRIDE" \
  "$MATCHED" \
  "$ACTIVE"
