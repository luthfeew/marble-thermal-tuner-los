#!/system/bin/sh
# Marble Thermal Tuner (LineageOS) - restore stock thermal configs on uninstall
case "$0" in
  */*) SCRIPT_DIR="${0%/*}" ;;
  *) SCRIPT_DIR="$(pwd)" ;;
esac
. "$SCRIPT_DIR/common.sh"

SVC=$(detect_thermal_svc)
CUR_SCONFIG=$(cat /sys/class/thermal/thermal_message/sconfig 2>/dev/null | tr -d '\r\n')

stop_thermal_svc "$SVC"

for f in $MANAGED_FILES; do
  rm -f "$OVERRIDE_DIR/$f" 2>/dev/null || true
done
sync 2>/dev/null || true

start_thermal_svc "$SVC" || true
if [ -n "$CUR_SCONFIG" ] && [ -w /sys/class/thermal/thermal_message/sconfig ]; then
  sleep 0.2
  echo "$CUR_SCONFIG" > /sys/class/thermal/thermal_message/sconfig 2>/dev/null || true
fi

rm -rf "$STATE_DIR" 2>/dev/null || true
exit 0
