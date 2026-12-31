#!/system/bin/sh
# Marble Thermal Tuner (LineageOS) - KernelSU hot install hook
case "$0" in
  */*) SCRIPT_DIR="${0%/*}" ;;
  *) SCRIPT_DIR="$(pwd)" ;;
esac
. "$SCRIPT_DIR/common.sh"

PROFILE=$(read_saved_profile)
/system/bin/sh "$MODDIR/apply.sh" "$PROFILE" hot
exit 0
