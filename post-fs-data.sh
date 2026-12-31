#!/system/bin/sh
# Marble Thermal Tuner (LineageOS) - stage override files early (before mi_thermald starts)
case "$0" in
  */*) SCRIPT_DIR="${0%/*}" ;;
  *) SCRIPT_DIR="$(pwd)" ;;
esac
. "$SCRIPT_DIR/common.sh"

PROFILE=$(read_saved_profile)
/system/bin/sh "$MODDIR/apply.sh" "$PROFILE" files >/dev/null 2>&1
exit 0
