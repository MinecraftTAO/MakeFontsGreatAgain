#!/system/bin/sh
# MFGA - GMS 字体屏蔽控制脚本
#
# 用法: sh action.sh [block|restore|status]
#   block    屏蔽: 禁用 GMS 字体组件 + 清理 GMS 字体缓存 (兼容 font_guard 只读挂载), 并记录开关状态
#   restore  恢复: 把 GMS 字体组件恢复为系统默认状态, 并清除开关状态
#   status   仅输出当前状态: 1=已屏蔽 0=未屏蔽 (供 WebUI 读取开关初始值)
#   (无参数) 管理器 Action 按钮: 按当前状态切换, 音量下键确认 / 音量上键退出
#

MODPATH=${0%/*}
[ "$MODPATH" = "$0" ] && MODPATH=.
ACTION="$1"
MODE="${MODE:-}"

GMS_PKG="com.google.android.gms"
COMP_UPDATE="com.google.android.gms.fonts.update.UpdateSchedulerService"
COMP_PROVIDER="com.google.android.gms.fonts.provider.FontsProvider"
GMS_COMPS="$COMP_UPDATE $COMP_PROVIDER"

STATE_DIR="/data/adb/mfga_lxgw_wenkai_mono_nerd"
FLAG="$STATE_DIR/gms_block"
USER_OFF="$STATE_DIR/gms_user_off"
NO_DUMP="$STATE_DIR/pm_dump_unreliable"

. "$MODPATH/font_guard.sh"

pm_ready() {
  command -v pm >/dev/null 2>&1 && pm path "$GMS_PKG" >/dev/null 2>&1
}

list_users() {
  for d in /data/user/*; do
    [ -d "$d" ] && echo "${d##*/}"
  done
}

gms_in_user() {
  pm path --user "$1" "$GMS_PKG" >/dev/null 2>&1
}

provider_listed_disabled() {
  pm dump "$GMS_PKG" 2>/dev/null | sed -n '/^ *disabledComponents:/,/:/p' | grep -q "^ *$COMP_PROVIDER *$"
}

system_server_pid() {
  pidof system_server 2>/dev/null | awk '{print $1}'
}

font_guard_active() {
  ss_pid=$(system_server_pid)
  [ -n "$ss_pid" ] && font_guard_is_ro_tmpfs "/proc/$ss_pid/mountinfo" /data/fonts/files
}

gms_font_files_present() {
  # 若 system_server 已看到 /data/fonts/files 的只读空 tmpfs 挂载，底层文件不会暴露给系统字体服务
  if font_guard_active; then
    return 1
  fi
  [ -n "$(find /data/fonts/files -type f 2>/dev/null | head -n 1)" ]
}

gms_is_blocked() {
  if pm_ready; then
    if provider_listed_disabled; then
      gms_font_files_present && return 1
      return 0
    fi
    if [ -f "$NO_DUMP" ] && [ -f "$FLAG" ]; then
      gms_font_files_present && return 1
      return 0
    fi
    return 1
  fi
  [ -f "$FLAG" ]
}

if [ "$ACTION" = "status" ]; then
  if gms_is_blocked; then echo 1; else echo 0; fi
  exit 0
fi

. "$MODPATH/lang/lang.sh"


CONFIRM_ACTION() {
  echo "$1"

  SECONDS_WAIT=10
  while true; do
    event=$(timeout $SECONDS_WAIT getevent -ql | grep -m 1 -E "KEY_VOLUMEUP|KEY_VOLUMEDOWN")

    if [ -z "$event" ]; then
      echo "$(msg NO_KEY_DEFAULT)"
      exit 0
    elif echo "$event" | grep -q "KEY_VOLUMEUP"; then
      echo "$(msg VOL_UP_EXIT)"
      exit 0
    elif echo "$event" | grep -q "KEY_VOLUMEDOWN"; then
      echo "$(msg VOL_DOWN)"
      break
    fi
  done
}

CHECK_PM() {
  echo "$(msg PM_CHECK)"
  if ! command -v pm >/dev/null 2>&1; then
    echo "$(msg PM_MISSING)"
    exit 1
  fi
  if ! pm path "$GMS_PKG" >/dev/null 2>&1; then
    echo "$(msg NO_GMS)"
    exit 1
  fi
}

DISABLE_GMSF() {
  echo "$(msg DISABLE_GMS)"
  USERS=$(list_users)
  [ -z "$USERS" ] && echo "$(msg NO_USER_PROFILE)"

  fail=0
  for U in $USERS; do
    gms_in_user "$U" || continue
    for C in $GMS_COMPS; do
      if ! pm disable --user "$U" "$GMS_PKG/$C" >/dev/null 2>&1; then
        echo "$(msg COMP_FAIL) user $U: $C"
        fail=1
      fi
    done
  done
  [ "$fail" -eq 0 ] && echo "$(msg DISABLE_DONE)"
  return $fail
}

ENABLE_GMSF() {
  echo "$(msg ENABLE_GMS)"
  USERS=$(list_users)
  [ -z "$USERS" ] && echo "$(msg NO_USER_PROFILE)"

  fail=0
  for U in $USERS; do
    gms_in_user "$U" || continue
    for C in $GMS_COMPS; do
      if ! pm default-state --user "$U" "$GMS_PKG/$C" >/dev/null 2>&1; then
        if ! pm enable --user "$U" "$GMS_PKG/$C" >/dev/null 2>&1; then
          echo "$(msg COMP_FAIL) user $U: $C"
          fail=1
        fi
      fi
    done
  done
  [ "$fail" -eq 0 ] && echo "$(msg ENABLE_DONE)"
  return $fail
}

DEL_GMSF() {
  echo "$(msg DEL_GMS_FONT)"
  del_fail=0

  # A failed early guard must not trigger a destructive fallback later in boot.
  if [ "$MFGA_BOOT" = 1 ]; then
    echo "Font guard: preserving underlying /data/fonts during boot."
  elif [ -d /data/fonts ]; then
    # A mount may be visible to system_server even if it is hidden here.
    SYSTEM_SERVER_PID=$(system_server_pid)
    SYSTEM_MOUNTS="/proc/$SYSTEM_SERVER_PID/mountinfo"
    if [ -z "$SYSTEM_SERVER_PID" ] || [ ! -r /proc/self/mountinfo ] || [ ! -r "$SYSTEM_MOUNTS" ]; then
      echo "Font guard: cannot verify mount state; skipping /data/fonts cleanup."
      del_fail=1
    else
      font_guard_has_mount_tree /proc/self/mountinfo /data/fonts
      self_mount=$?
      font_guard_has_mount_tree "$SYSTEM_MOUNTS" /data/fonts
      system_mount=$?
      if [ "$self_mount" -eq 0 ] || [ "$system_mount" -eq 0 ]; then
        echo "Font guard: mounted font directories detected; skipping /data/fonts cleanup."
      elif [ "$self_mount" -ne 1 ] || [ "$system_mount" -ne 1 ] || [ -L /data/fonts ]; then
        echo "Font guard: unsafe or unknown mount state; skipping /data/fonts cleanup."
        del_fail=1
      else
        echo "$(msg DEL_DATA_FONTS)"
        cmd font clear >/dev/null 2>&1
        # 保留 /data/fonts/config 和 /data/fonts/files 目录本身（及其权限/SELinux 标签），仅清空目录内缓存
        for entry in /data/fonts/*; do
          [ -e "$entry" ] || continue
          case "$entry" in
            /data/fonts/config|/data/fonts/files)
              if [ -d "$entry" ] && [ ! -L "$entry" ]; then
                find "$entry" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + || del_fail=1
              fi
              ;;
            *)
              rm -rf -- "$entry" || del_fail=1
              ;;
          esac
        done
        [ "$del_fail" -eq 0 ] && echo "$(msg DEL_DATA_DONE)"
      fi
    fi
  fi

  for D in /data/user/*/"$GMS_PKG"/files/fonts* /data/user_de/*/"$GMS_PKG"/files/fonts* /data/user/*/"$GMS_PKG"/cache/fonts*; do
    [ -e "$D" ] && { rm -rf "$D" || del_fail=1; }
  done
  [ "$del_fail" -eq 0 ] && echo "$(msg DEL_ALL_DONE)"
  return "$del_fail"
}

DO_BLOCK() {
  echo "$(msg GMS_START)"
  echo "$(msg GMS_TEST)"
  CHECK_PM
  DISABLE_GMSF
  rc=$?
  DEL_GMSF || rc=1
  if [ "$rc" -eq 0 ]; then
    mkdir -p "$STATE_DIR" && rm -f "$USER_OFF" && : > "$FLAG"
    if provider_listed_disabled; then
      rm -f "$NO_DUMP"
    else
      : > "$NO_DUMP"
    fi
  fi
  return $rc
}

DO_RESTORE() {
  echo "$(msg GMS_RESTORE_START)"
  CHECK_PM
  ENABLE_GMSF
  rc=$?
  if [ "$rc" -eq 0 ]; then
    mkdir -p "$STATE_DIR" && rm -f "$FLAG" "$NO_DUMP" && : > "$USER_OFF"
    if font_guard_active; then
      echo "Font guard: read-only /data/fonts guard is still mounted; reboot to release it."
    fi
  fi
  return $rc
}


echo "$(msg POWERED)"

if [ -z "$ACTION" ]; then
  if [ "$MODE" != "web" ]; then
    echo "$(msg KEY_WARNING)"
  fi
  if gms_is_blocked; then
    echo "$(msg GMS_STATE_ON)"
    [ "$MODE" != "web" ] && CONFIRM_ACTION "$(msg ACTION_CONFIRM_RESTORE)"
    ACTION="restore"
  else
    echo "$(msg GMS_STATE_OFF)"
    [ "$MODE" != "web" ] && CONFIRM_ACTION "$(msg ACTION_CONFIRM_BLOCK)"
    ACTION="block"
  fi
fi

case "$ACTION" in
  block)   DO_BLOCK ;;
  restore) DO_RESTORE ;;
  *)       echo "usage: sh action.sh [block|restore|status]"; exit 2 ;;
esac
RC=$?

if [ "$MODE" != "web" ] && [ -z "$1" ]; then
  echo "$(msg ALL_DONE)"
  echo "$(msg WAIT_TOUCH)"
  getevent -l | grep -m 1 "BTN_TOUCH"
  echo "$(msg TOUCH_EXIT)"
fi

exit $RC
