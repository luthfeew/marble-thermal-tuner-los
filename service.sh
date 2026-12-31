#!/system/bin/sh
# Marble Thermal Tuner (LineageOS) - late boot verification & hot reload
case "$0" in
  */*) SCRIPT_DIR="${0%/*}" ;;
  *) SCRIPT_DIR="$(pwd)" ;;
esac
. "$SCRIPT_DIR/common.sh"

i=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ] && [ $i -lt 120 ]; do
  sleep 1
  i=$((i + 1))
done
sleep 2

PROFILE=$(read_saved_profile)

# If stock is selected and nothing is overridden and the daemon is already up,
# there is nothing to do. Otherwise (re)apply so mi_thermald loads the profile.
if [ "$PROFILE" = "stock" ] && [ "$(override_count)" -eq 0 ] && [ -n "$(thermal_pid)" ]; then
  exit 0
fi

/system/bin/sh "$MODDIR/apply.sh" "$PROFILE" hot >/dev/null 2>&1
exit 0
