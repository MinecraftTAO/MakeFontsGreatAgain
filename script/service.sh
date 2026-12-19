#!/system/bin/sh
MODDIR=${0%/*}
[ "$MODDIR" = "$0" ] && MODDIR=.
MODPATH="$MODDIR"

STATE_DIR="/data/adb/mfga_lxgw_wenkai_mono_nerd"
FLAG="$STATE_DIR/gms_block"
USER_OFF="$STATE_DIR/gms_user_off"
LOG="$STATE_DIR/boot.log"

mlog() { echo "$(date '+%m-%d %H:%M:%S') $*" >> "$LOG" 2>/dev/null; }

. "$MODPATH/lang/lang.sh"
. "$MODPATH/font_guard.sh"

# 精确等待系统核心服务全部启动完毕
i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ $i -lt 150 ]; do
  sleep 2
  i=$((i + 1))
done

# 发送开机通知
su -lp 2000 -c "cmd notification post -S bigtext -t '$NOTIFY_TITLE' '$NOTIFY_TAG' '$NOTIFY_BODY'"

# 取消部分特定 APP 内置字体权限（若未安装对应 APP，find 报目录不存在属正常现象）
find /data/user/0/com.dragon.read/files/font -type f \( -iname "*.ttf" -o -iname "*.otf" -o -iname "*.ttc" \) -exec chmod 000 {} \; 2>/dev/null
find /data/user/0/com.qidian.QDReader/files/truetype_fonts -type f \( -iname "*.ttf" -o -iname "*.otf" -o -iname "*.ttc" \) -exec chmod 000 {} \; 2>/dev/null

if [ ! -f "$USER_OFF" ]; then
  # 挂载是否对字体服务可见，比脚本自身看到的挂载更重要。
  SYSTEM_SERVER_PID=$(pidof system_server 2>/dev/null | awk '{print $1}')
  if [ -z "$SYSTEM_SERVER_PID" ] || [ ! -r "/proc/$SYSTEM_SERVER_PID/mountinfo" ]; then
    font_guard_log "ERROR: cannot inspect system_server mountinfo"
  else
    font_guard_log "system_server mount namespace $(readlink "/proc/$SYSTEM_SERVER_PID/ns/mnt")"
    for dir in /data/fonts/config /data/fonts/files; do
      if font_guard_is_ro_tmpfs "/proc/$SYSTEM_SERVER_PID/mountinfo" "$dir"; then
        font_guard_log "system_server sees read-only tmpfs at $dir"
      else
        font_guard_log "ERROR: system_server does not see a read-only tmpfs at $dir; protection is not verified"
      fi
    done
  fi

  # 后台执行 GMS 字体服务禁用与缓存清理，支持重试与后续复检
  (
    mkdir -p "$STATE_DIR"
    [ -f "$LOG" ] && [ "$(wc -c < "$LOG" 2>/dev/null)" -gt 65536 ] && : > "$LOG"
    mlog "service: boot_completed=$(getprop sys.boot_completed)"

    apply_block() {
      n=0
      while [ $n -lt 10 ]; do
        n=$((n + 1))
        out=$(MODE=web sh "$MODDIR/action.sh" block 2>&1); rc=$?
        if [ "$rc" -eq 0 ] && [ "$(sh "$MODDIR/action.sh" status 2>/dev/null)" = "1" ]; then
          mlog "service: block ok (try $n)"
          return 0
        fi
        mlog "service: block failed rc=$rc (try $n): $(echo "$out" | tail -n 2 | tr '\n' ' ')"
        sleep 6
      done
      return 1
    }

    apply_block || mlog "service: gave up applying block"

    for w in 60 120; do
      sleep "$w"
      [ ! -f "$USER_OFF" ] && [ -f "$FLAG" ] || break
      if [ "$(sh "$MODDIR/action.sh" status 2>/dev/null)" != "1" ]; then
        mlog "service: recheck found block lost, re-applying"
        apply_block
      fi
    done
  ) </dev/null >/dev/null 2>&1 &
fi
