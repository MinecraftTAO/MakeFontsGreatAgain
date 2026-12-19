#!/system/bin/sh

FONT_GUARD_LOG="$MODPATH/font-guard.log"

font_guard_log() {
  printf '%s\n' "$*" >> "$FONT_GUARD_LOG" 2>/dev/null
  /system/bin/log -t MFGA-FontGuard "$*" 2>/dev/null || :
}

# mountinfo: the separator before the filesystem type is a literal " - ".
font_guard_is_mount() {
  [ -r "$1" ] || return 2
  awk -v path="$2" '$5 == path { found = 1 } END { exit !found }' "$1"
}

font_guard_has_mount_tree() {
  [ -r "$1" ] || return 2
  result=$(awk -v path="$2" '$5 == path || index($5, path "/") == 1 { found = 1 } END { if (NR > 0) print found + 0 }' "$1") || return 2
  case "$result" in
    1) return 0 ;;
    0) return 1 ;;
    *) return 2 ;;
  esac
}

font_guard_is_ro_tmpfs() {
  [ -r "$1" ] || return 2
  awk -v path="$2" '
    $5 == path {
      count++
      split($6, opts, ",")
      ro = 0
      for (i in opts) if (opts[i] == "ro") ro = 1
      for (i = 7; i <= NF; i++) {
        if ($i == "-") {
          if ($(i + 1) == "tmpfs" && ro) found = 1
          break
        }
      }
    }
    END { exit !(count == 1 && found) }
  ' "$1"
}
