#!/system/bin/sh
# Marble Thermal Tuner (LineageOS) - shared constants and helpers
# Sourced by apply.sh, status.sh, post-fs-data.sh, service.sh, hotinstall.sh,
# uninstall.sh and customize.sh.

export PATH="/data/adb/ksu/bin:/system/bin:/vendor/bin:/sbin:/usr/bin:$PATH"

if [ -z "$MODDIR" ]; then
  case "$0" in
    */*) MODDIR="${0%/*}" ;;
    *) MODDIR="$(pwd)" ;;
  esac
fi

MODID="marble_thermal_tuner_los"
STATE_DIR="/data/adb/marble_thermal_tuner_los"
PROFILE_FILE="$STATE_DIR/profile"
BACKUP_PROFILE_FILE="$MODDIR/saved_profile"
LOG_FILE="$STATE_DIR/apply.log"

# mi_thermald prefers this directory over /vendor/etc, so no bind mounts and
# no writes to /vendor are needed (systemless + OTA safe).
OVERRIDE_DIR="/data/vendor/thermal/config"

MANAGED_FILES="thermal-mgame.conf thermal-hp-mgame.conf thermal-tgame.conf thermal-cgame.conf thermal-per-cgame.conf thermal-yuanshen.conf thermal-per-normal.conf"

DEFAULT_PROFILE="stock"
TEMP_MIN=38
TEMP_MAX=55
BALANCED_BASE=46
PERFORMANCE_BASE=49
LINEAGE_DEFAULT_SCONFIG=20

# Canonical profiles:
#   stock | balanced:<38..55> | performance:<38..55> | bypass
# Legacy aliases from the old HyperOS module are accepted.
canonical_profile() {
  raw="$1"
  case "$raw" in
    stock)
      echo "stock"
      return 0
      ;;
    bypass|unleashed|unleashed:*)
      echo "bypass"
      return 0
      ;;
    gaming|balanced)
      echo "balanced:$BALANCED_BASE"
      return 0
      ;;
    cooler|performance)
      echo "performance:$PERFORMANCE_BASE"
      return 0
      ;;
    balanced:*|performance:*)
      mode="${raw%%:*}"
      temp="${raw#*:}"
      case "$temp" in
        ''|*[!0-9]*) return 1 ;;
      esac
      # Strip leading zeroes so shell arithmetic never treats the value as octal.
      temp=$(printf '%s' "$temp" | sed 's/^0*//')
      [ -z "$temp" ] && temp=0
      if [ "$temp" -lt "$TEMP_MIN" ] || [ "$temp" -gt "$TEMP_MAX" ]; then
        return 1
      fi
      echo "$mode:$temp"
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

profile_mode() {
  case "$1" in
    *:*) echo "${1%%:*}" ;;
    *) echo "$1" ;;
  esac
}

profile_temp() {
  case "$1" in
    *:*) echo "${1#*:}" ;;
    *) echo 0 ;;
  esac
}

profile_to_dir() {
  case "$1" in
    stock) echo "" ;;
    bypass) echo "bypass" ;;
    balanced:*) echo "balanced/t${1#*:}" ;;
    performance:*) echo "performance/t${1#*:}" ;;
    *) echo "" ;;
  esac
}

read_saved_profile() {
  p=""
  if [ -f "$PROFILE_FILE" ]; then
    p=$(cat "$PROFILE_FILE" 2>/dev/null | tr -d '\r\n')
  fi
  c=$(canonical_profile "$p" 2>/dev/null) || c=""
  if [ -z "$c" ]; then
    p=""
    if [ -f "$BACKUP_PROFILE_FILE" ]; then
      p=$(cat "$BACKUP_PROFILE_FILE" 2>/dev/null | tr -d '\r\n')
    fi
    c=$(canonical_profile "$p" 2>/dev/null) || c=""
  fi
  [ -z "$c" ] && c="$DEFAULT_PROFILE"
  echo "$c"
}

persist_profile() {
  profile="$1"
  mkdir -p "$STATE_DIR" 2>/dev/null || true
  echo "$profile" > "$PROFILE_FILE" 2>/dev/null || true
  chmod 0644 "$PROFILE_FILE" 2>/dev/null || true
  echo "$profile" > "$BACKUP_PROFILE_FILE" 2>/dev/null || true
  chmod 0644 "$BACKUP_PROFILE_FILE" 2>/dev/null || true
  sync 2>/dev/null || true
}

ensure_override_dir() {
  mkdir -p "$OVERRIDE_DIR" 2>/dev/null || true
  chmod 0771 "$OVERRIDE_DIR" 2>/dev/null || true
  chown 0:1000 "$OVERRIDE_DIR" 2>/dev/null || true
}

override_count() {
  n=0
  for f in $MANAGED_FILES; do
    [ -f "$OVERRIDE_DIR/$f" ] && n=$((n + 1))
  done
  echo "$n"
}

matched_count() {
  prof="$1"
  dir=$(profile_to_dir "$prof")
  n=0
  if [ -z "$dir" ] || [ ! -d "$MODDIR/profiles/$dir" ]; then
    echo 0
    return
  fi
  for f in $MANAGED_FILES; do
    if [ -f "$OVERRIDE_DIR/$f" ] && [ -f "$MODDIR/profiles/$dir/$f" ] && \
       cmp -s "$OVERRIDE_DIR/$f" "$MODDIR/profiles/$dir/$f" 2>/dev/null; then
      n=$((n + 1))
    fi
  done
  echo "$n"
}

thermal_pid() {
  p=$(pidof mi_thermald 2>/dev/null)
  set -- $p
  echo "${1:-}"
}

detect_thermal_svc() {
  svc=$(/system/bin/getprop 2>/dev/null | sed -n 's/^\[init\.svc\.\([^]]*mi_thermald[^]]*\)\]:.*/\1/p' | head -n 1)
  [ -z "$svc" ] && svc="mi_thermald"
  echo "$svc"
}

stop_thermal_svc() {
  svc="$1"
  /system/bin/stop "$svc" 2>/dev/null || true
  i=0
  while [ $i -lt 20 ]; do
    [ -z "$(thermal_pid)" ] && return 0
    sleep 0.1
    i=$((i + 1))
  done
  if [ -n "$(thermal_pid)" ]; then
    kill $(thermal_pid) 2>/dev/null || true
    sleep 0.2
  fi
  return 0
}

start_thermal_svc() {
  svc="$1"
  /system/bin/start "$svc" 2>/dev/null || true
  i=0
  while [ $i -lt 25 ]; do
    [ -n "$(thermal_pid)" ] && return 0
    sleep 0.1
    i=$((i + 1))
  done
  return 1
}

sanitize_int() {
  case "$1" in
    ''|*[!0-9-]*) echo 0 ;;
    *) echo "$1" ;;
  esac
}
