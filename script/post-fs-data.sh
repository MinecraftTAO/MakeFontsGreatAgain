#!/system/bin/sh
MODPATH=${0%/*}
[ "$MODPATH" = "$0" ] && MODPATH=.
. "$MODPATH/font_guard.sh"

STATE_DIR="/data/adb/mfga_lxgw_wenkai_mono_nerd"
USER_OFF="$STATE_DIR/gms_user_off"

# Keep only the current boot's diagnostics; never erase underlying fonts when guard succeeds.
: > "$FONT_GUARD_LOG"

if [ -f "$USER_OFF" ]; then
  font_guard_log "Font guard: skipped (GMS font blocking disabled by user)"
  exit 0
fi

font_guard_log "Font guard: starting; mount namespace $(readlink /proc/self/ns/mnt)"

purge_unmounted_contents() {
  # Fallback only when read-only tmpfs guard cannot be mounted on this ROM:
  # purge cached files early (before FontManagerService starts), preserving config/files dirs.
  for sub in /data/fonts/config /data/fonts/files; do
    if [ -d "$sub" ] && [ ! -L "$sub" ]; then
      if [ -r /proc/self/mountinfo ] && font_guard_has_mount_tree /proc/self/mountinfo "$sub"; then
        continue
      fi
      find "$sub" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null
    fi
  done
  font_guard_log "Fallback: purged cached files inside /data/fonts/{config,files} (preserved mountpoint dirs)"
}

for dir in /data/fonts /data/fonts/config /data/fonts/files; do
  if [ -L "$dir" ] || [ ! -d "$dir" ]; then
    font_guard_log "WARN: missing or unsafe directory: $dir; skipping tmpfs guard"
    purge_unmounted_contents
    exit 0
  fi
done

if [ ! -r /proc/self/mountinfo ]; then
  font_guard_log "ERROR: cannot read mountinfo"
  exit 1
fi

for dir in /data/fonts/config /data/fonts/files; do
  font_guard_has_mount_tree /proc/self/mountinfo "$dir"
  result=$?
  case "$result" in
    0) font_guard_log "ERROR: existing mount at or below $dir; refusing to replace it"; exit 1 ;;
    1) ;;
    *) font_guard_log "ERROR: failed to inspect mountinfo for $dir"; exit 1 ;;
  esac
done

inspect_dir_spec() {
  dir=$1
  label=$(ls -Zd "$dir" 2>/dev/null | awk '{print $1}')
  attrs=$(stat -c '%u %g %a' "$dir" 2>/dev/null)
  set -- $attrs
  uid=$1
  gid=$2
  mode=$3

  case "$label" in
    u:object_r:system_data_file:s0|u:object_r:font_data_file:s0) ;;
    *) font_guard_log "WARN: unexpected SELinux label at $dir: $label"; return 1 ;;
  esac

  case "$uid:$gid:$mode" in
    ''|*[!0-9:]*) font_guard_log "WARN: unexpected ownership or mode at $dir: $attrs"; return 1 ;;
  esac

  SPEC_CTX="$label"
  SPEC_UID="$uid"
  SPEC_GID="$gid"
  SPEC_MODE="0${mode#0}"
  return 0
}

mount_guard() {
  dir=$1
  context=$2
  uid=$3
  gid=$4
  mode=$5
  if ! mount -t tmpfs -o "ro,nodev,nosuid,mode=$mode,uid=$uid,gid=$gid,context=$context" tmpfs "$dir" 2>> "$FONT_GUARD_LOG"; then
    font_guard_log "WARN: mount failed at $dir ($context, $uid:$gid:$mode)"
    return 1
  fi
  font_guard_log "Mounted $dir ($context, $uid:$gid:$mode)"
  return 0
}

rollback_guard() {
  dir=$1
  if umount "$dir" 2>> "$FONT_GUARD_LOG"; then
    font_guard_log "Rolled back $dir"
  else
    font_guard_log "ERROR: rollback failed at $dir; partial protection may remain until reboot"
  fi
}

if ! inspect_dir_spec /data/fonts/config; then
  purge_unmounted_contents
  exit 0
fi
CFG_CTX="$SPEC_CTX"; CFG_UID="$SPEC_UID"; CFG_GID="$SPEC_GID"; CFG_MODE="$SPEC_MODE"

if ! inspect_dir_spec /data/fonts/files; then
  purge_unmounted_contents
  exit 0
fi
FILES_CTX="$SPEC_CTX"; FILES_UID="$SPEC_UID"; FILES_GID="$SPEC_GID"; FILES_MODE="$SPEC_MODE"

if ! mount_guard /data/fonts/config "$CFG_CTX" "$CFG_UID" "$CFG_GID" "$CFG_MODE"; then
  purge_unmounted_contents
  exit 0
fi
if ! font_guard_is_ro_tmpfs /proc/self/mountinfo /data/fonts/config; then
  font_guard_log "WARN: config mount is not a read-only tmpfs"
  rollback_guard /data/fonts/config
  purge_unmounted_contents
  exit 0
fi

if ! mount_guard /data/fonts/files "$FILES_CTX" "$FILES_UID" "$FILES_GID" "$FILES_MODE"; then
  rollback_guard /data/fonts/config
  purge_unmounted_contents
  exit 0
fi
if ! font_guard_is_ro_tmpfs /proc/self/mountinfo /data/fonts/files; then
  font_guard_log "WARN: files mount is not a read-only tmpfs"
  rollback_guard /data/fonts/files
  rollback_guard /data/fonts/config
  purge_unmounted_contents
  exit 0
fi

font_guard_log "Local mounts are read-only; awaiting system_server verification"
