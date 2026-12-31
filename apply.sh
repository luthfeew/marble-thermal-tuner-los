#!/system/bin/sh
# Marble Thermal Tuner (LineageOS) - apply profile & hot reload engine
# Usage: apply.sh <profile> [hot|files]
#   hot   : write overrides, restart mi_thermald, restore sconfig (default)
#   files : write overrides only (used by post-fs-data before mi_thermald starts)

case "$0" in
  */*) SCRIPT_DIR="${0%/*}" ;;
  *) SCRIPT_DIR="$(pwd)" ;;
esac
. "$SCRIPT_DIR/common.sh"

RAW="$1"
MODE="${2:-hot}"

if [ -z "$RAW" ]; then
  echo "ERROR: profile argument required (stock|balanced:<38-55>|performance:<38-55>|bypass)" >&2
  exit 1
fi

case "$MODE" in
  hot|files) ;;
  *)
    echo "ERROR: invalid mode '$MODE' (expected hot or files)" >&2
    exit 1
    ;;
esac

PROFILE=$(canonical_profile "$RAW") || {
  echo "ERROR: invalid profile '$RAW' (expected stock, balanced:<38-55>, performance:<38-55>, bypass)" >&2
  exit 1
}

DIR=$(profile_to_dir "$PROFILE")
SRC_DIR=""

if [ "$PROFILE" != "stock" ]; then
  SRC_DIR="$MODDIR/profiles/$DIR"
  if [ ! -d "$SRC_DIR" ]; then
    echo "ERROR: profile files not found: $SRC_DIR" >&2
    exit 1
  fi
  MISSING=""
  for f in $MANAGED_FILES; do
    [ -f "$SRC_DIR/$f" ] || MISSING="$MISSING $f"
  done
  if [ -n "$MISSING" ]; then
    echo "ERROR: profile is incomplete, missing:$MISSING" >&2
    exit 1
  fi
fi

mkdir -p "$STATE_DIR" 2>/dev/null || true
persist_profile "$PROFILE"

SVC="mi_thermald"
CUR_SCONFIG=""
if [ "$MODE" = "hot" ]; then
  SVC=$(detect_thermal_svc)
  CUR_SCONFIG=$(cat /sys/class/thermal/thermal_message/sconfig 2>/dev/null | tr -d '\r\n')
  stop_thermal_svc "$SVC"
fi

ensure_override_dir

for f in $MANAGED_FILES; do
  rm -f "$OVERRIDE_DIR/$f" 2>/dev/null || true
done

FAILED=0
if [ "$PROFILE" != "stock" ]; then
  for f in $MANAGED_FILES; do
    DST="$OVERRIDE_DIR/$f"
    if cp -f "$SRC_DIR/$f" "$DST" 2>/dev/null; then
      chmod 0644 "$DST" 2>/dev/null || true
      chown 0:0 "$DST" 2>/dev/null || true
      chcon u:object_r:thermal_data_file:s0 "$DST" 2>/dev/null || true
    else
      echo "WARN: failed to write $DST" >&2
      FAILED=$((FAILED + 1))
    fi
  done
fi

sync 2>/dev/null || true

PID=""
TARGET_SCONFIG=""
if [ "$MODE" = "hot" ]; then
  start_thermal_svc "$SVC" || true
  TARGET_SCONFIG="${CUR_SCONFIG:-$LINEAGE_DEFAULT_SCONFIG}"
  if [ -n "$TARGET_SCONFIG" ] && [ -w /sys/class/thermal/thermal_message/sconfig ]; then
    sleep 0.2
    echo "$TARGET_SCONFIG" > /sys/class/thermal/thermal_message/sconfig 2>/dev/null || true
  fi
  sleep 0.1
  PID=$(thermal_pid)
fi

FILES=$(override_count)
if [ "$PROFILE" = "stock" ]; then
  MATCHED=$((7 - FILES))
  [ "$MATCHED" -lt 0 ] && MATCHED=0
else
  MATCHED=$(matched_count "$PROFILE")
fi
TEMP=$(profile_temp "$PROFILE")

if [ "$MODE" = "hot" ]; then
  MSG="OK mode=hot profile=$PROFILE temp=$TEMP dir=${DIR:-none} files=$FILES matched=$MATCHED pid=${PID:-none} svc=$SVC sconfig=${TARGET_SCONFIG:-none}"
else
  MSG="OK mode=files profile=$PROFILE temp=$TEMP dir=${DIR:-none} files=$FILES matched=$MATCHED"
fi

echo "$(date '+%Y-%m-%d %H:%M:%S') $MSG failed=$FAILED" >> "$LOG_FILE" 2>/dev/null || true
if [ -f "$LOG_FILE" ]; then
  tail -n 80 "$LOG_FILE" > "${LOG_FILE}.tmp" 2>/dev/null && mv -f "${LOG_FILE}.tmp" "$LOG_FILE" 2>/dev/null || true
fi

echo "$MSG"
exit 0
