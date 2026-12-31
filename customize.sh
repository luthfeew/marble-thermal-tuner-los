#!/system/bin/sh
# Marble Thermal Tuner (LineageOS) - KernelSU/Magisk installer script
SKIPUNZIP=0

MODDIR="$MODPATH"
. "$MODPATH/common.sh"

VERSION=$(grep -m1 '^version=' "$MODPATH/module.prop" 2>/dev/null | cut -d= -f2 | tr -d '\r\n')
DEVICE=$(getprop ro.product.vendor.device 2>/dev/null)
[ -z "$DEVICE" ] && DEVICE=$(getprop ro.product.device 2>/dev/null)
ROM=$(getprop ro.lineage.version 2>/dev/null)
[ -z "$ROM" ] && ROM=$(getprop ro.modversion 2>/dev/null)

ui_print "============================================="
ui_print "  Marble Thermal Tuner ${VERSION:-v1.0} (LineageOS)"
ui_print "============================================="
ui_print "- Device: ${DEVICE:-unknown}"
ui_print "- ROM: ${ROM:-unknown}"

if [ "$DEVICE" != "marble" ] && [ "$DEVICE" != "marblein" ]; then
  ui_print "! Warning: built for POCO F5 / Redmi Note 12 Turbo (marble)."
  ui_print "! Continuing installation anyway..."
fi

if [ ! -f /vendor/etc/thermal-mgame.conf ]; then
  ui_print "! Warning: /vendor/etc/thermal-mgame.conf not found."
  ui_print "! This module expects a Xiaomi mi_thermald vendor partition."
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
for s in common.sh apply.sh status.sh post-fs-data.sh service.sh hotinstall.sh uninstall.sh customize.sh; do
  [ -f "$MODPATH/$s" ] && set_perm "$MODPATH/$s" 0 0 0755
done
[ -f "$MODPATH/META-INF/com/google/android/update-binary" ] && set_perm "$MODPATH/META-INF/com/google/android/update-binary" 0 0 0755

# Preserve the saved profile across module updates.
OLD=""
[ -f "$PROFILE_FILE" ] && OLD=$(cat "$PROFILE_FILE" 2>/dev/null | tr -d '\r\n')
if [ -z "$OLD" ] && [ -f "$MODPATH/saved_profile" ]; then
  OLD=$(cat "$MODPATH/saved_profile" 2>/dev/null | tr -d '\r\n')
fi
if [ -n "$OLD" ]; then
  NEW=$(canonical_profile "$OLD" 2>/dev/null) || NEW=""
  [ -z "$NEW" ] && NEW="$DEFAULT_PROFILE"
  ui_print "- Preserving saved profile: $NEW"
else
  NEW="$DEFAULT_PROFILE"
  ui_print "- Default profile: stock (open WebUI to choose a limit)"
fi

mkdir -p "$STATE_DIR" 2>/dev/null || true
echo "$NEW" > "$PROFILE_FILE" 2>/dev/null || true
echo "$NEW" > "$MODPATH/saved_profile" 2>/dev/null || true
chmod 0644 "$PROFILE_FILE" "$MODPATH/saved_profile" 2>/dev/null || true

# Ask KernelSU (32700+) to run hotinstall.sh right after installation.
export MODULE_HOT_INSTALL_REQUEST=true
export MODULE_HOT_RUN_SCRIPT=hotinstall.sh

ui_print "- Profiles: Stock, Seimbang (38-55 C), Performa (38-55 C), Bypass."
ui_print "- Overrides via /data/vendor/thermal/config (systemless, no /vendor writes)."
ui_print "- Open KernelSU Manager > Modules > WebUI to set your thermal limit."
