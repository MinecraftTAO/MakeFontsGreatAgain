SKIPUNZIP=0
. "$MODPATH/lang/lang.sh"

# disable/remove 只影响下次启动。只查安装进程的实时视图，不查待安装的 $MODPATH。
if [ "${BOOTMODE:-false}" = true ]; then
  for weight in 200 300 400 700; do
    if [ -f "/system/fonts/$weight.ttf" ]; then
      abort "$(msg FONT_MOUNT_CONFLICT) (/system/fonts/$weight.ttf)"
    fi
  done
fi

# 通过挂载检查后再迁移旧版 ID 和状态。
LEGACY_MOD_DIR="/data/adb/modules/MFGA_wenkai_mono_nerd"
if [ -d "$LEGACY_MOD_DIR" ]; then
  ui_print "- 检测到旧版模块 (MFGA_wenkai_mono_nerd)，已标记为重启后自动移除"
  touch "$LEGACY_MOD_DIR/disable" "$LEGACY_MOD_DIR/remove"
fi
LEGACY_STATE_DIR="/data/adb/MFGA_wenkai_mono_nerd"
NEW_STATE_DIR="/data/adb/mfga_lxgw_wenkai_mono_nerd"
if [ -d "$LEGACY_STATE_DIR" ] && [ ! -d "$NEW_STATE_DIR" ]; then
  mkdir -p "$NEW_STATE_DIR"
  [ -f "$LEGACY_STATE_DIR/gms_user_off" ] && cp -f "$LEGACY_STATE_DIR/gms_user_off" "$NEW_STATE_DIR/gms_user_off"
  [ -f "$LEGACY_STATE_DIR/gms_block" ] && cp -f "$LEGACY_STATE_DIR/gms_block" "$NEW_STATE_DIR/gms_block"
fi

version_check() {
  if [ -d /data/adb/ksu ]; then
    if [ -z "$KSU_VER_CODE" ] || [ -z "$KSU_KERNEL_VER_CODE" ]; then
      ui_print "$(msg KSUV_NOFOUND)"
    elif [ "$KSU_VER_CODE" -lt 11986 ] || [ "$KSU_KERNEL_VER_CODE" -lt 11986 ]; then
      ui_print "$(msg KSU_LOW)"
      abort
    fi

  elif [ -d /data/adb/magisk ]; then
    if [ -z "$MAGISK_VER_CODE" ]; then
      ui_print "$(msg MAGISKV_NOFOUND)"
    elif [ "$MAGISK_VER_CODE" -lt 28000 ]; then
      ui_print "$(msg MAGISK_LOW)"
      abort
    fi
  fi
}
version_check

if [ "$API" -le 32 ]; then
  ui_print "$(msg ANDROID_12_OR_LOWER)"
  mv -f "$MODPATH/system/fonts/NotoColorEmoji-fallback.ttf" "$MODPATH/system/fonts/NotoColorEmoji.ttf"
else
  ui_print "$(msg ANDROID_13_OR_HIGHER)"
  rm -f "$MODPATH/system/fonts/NotoColorEmoji-fallback.ttf"
fi

if [ -d "/data/adb/modules/playintegrityfix" ]; then
  [ -d "/data/adb/ksu" ] && ui_print "$(msg PIF_WARNING_KSU)" && ui_print "$(msg PIF_WARNING_KSU2)"
  [ -d "/data/adb/magisk" ] && ui_print "$(msg PIF_WARNING_MAGISK)"
fi

MFGA_OLD_ID="/data/adb/modules/Colorfontsproject"
[ -d "$MFGA_OLD_ID" ] && ui_print "$(msg MODULE_OBSOLETE)" && touch "$MFGA_OLD_ID/remove"

MOD_INSTALLED="/data/adb/modules/mfga_lxgw_wenkai_mono_nerd"
deleted_fonts=0
for f in "$MOD_INSTALLED"/system/fonts/*.disabled "$MODPATH"/system/fonts/*.disabled; do
    [ -e "$f" ] && rm -f -- "$f" && deleted_fonts=1
done
[ "$deleted_fonts" -eq 1 ] && ui_print "$(msg FONT_BLOCK_DISABLED)"
deleted_backup=0
for f in "$MOD_INSTALLED"/uni_backup/*.* "$MODPATH"/uni_backup/*.*; do
    [ -e "$f" ] && rm -f -- "$f" && deleted_backup=1
done
[ "$deleted_backup" -eq 1 ] && ui_print "$(msg UNI_BLOCK_DISABLED)"

STATE_DIR="/data/adb/mfga_lxgw_wenkai_mono_nerd"
if [ ! -f "$STATE_DIR/gms_user_off" ]; then
  mkdir -p "$STATE_DIR"
  : > "$STATE_DIR/gms_block"
fi

MIUI_NAM=$(getprop ro.miui.ui.version.name)
MIOS_NAM=$(getprop ro.mi.os.version.name)
if [[ -n "$MIUI_NAM" || -n "$MIOS_NAM" ]]; then
  ui_print "$(msg XIAOMI_KEEP)"
else
  ui_print "$(msg NON_XIAOMI_REMOVE)"
  rm -rf "$MODPATH/zygisk"
fi

. "$MODPATH/search_dirs.sh"

# ==========================================
# 智能暴力劫持所有英文字体
# ==========================================
ui_print "- 正在启动原生英文字体全盘劫持……"

# 预设模块中的各字重母本文件
FONT_200="$MODPATH/system/fonts/200.ttf"
FONT_300="$MODPATH/system/fonts/300.ttf"
FONT_400="$MODPATH/system/fonts/400.ttf"
FONT_700="$MODPATH/system/fonts/700.ttf"
FONT_LATIN_REG="$MODPATH/system/fonts/Roboto-Regular.ttf"
FONT_LATIN_ITAL="$MODPATH/system/fonts/Roboto-Italic.ttf"

# 单字面静态和可变字体均可替换；集合、异常文件和受保护的同族成员保留原厂。
rom_font_is_single() {
  local bytes
  case "${1##*/}" in
    *[Cc][Ll][Oo][Cc][Kk]*|*.ttc) return 1 ;;
  esac
  case " $PLAN " in *" -${1##*/} "*) return 1 ;; esac
  bytes=$(stat -L -c %s "$1" 2>/dev/null) || return 1
  LC_ALL=C awk -v mode=single -v path="$1" -v filesize="$bytes" \
    -f "$MODPATH/font_families.awk" </dev/null
}

# 遍历系统可能存放字体的所有挂载点（统一规范落盘到 $MODPATH/system/... 下，避免 KernelSU OverlayFS 挂载与 SELinux 上下文异常）
for partition in system product system_ext; do
  FONT_DIR="/$partition/fonts"
  if [ "$partition" = system ]; then
    MOD_FONT_DIR="$MODPATH/system/fonts"
    SAME_PARTITION=1
  else
    [ -d "$FONT_DIR" ] || FONT_DIR="/system/$partition/fonts"
    MOD_FONT_DIR="$MODPATH/system/$partition/fonts"
    SAME_PARTITION=0
  fi
  if [ -d "$FONT_DIR" ]; then
    # 扩展到同族的其他文件名。锁屏/无法安全覆盖的集合则整族跳过。
    PLAN=""
    CONFIG="${FONT_DIR%/fonts}/etc/fonts_customization.xml"
    [ -f "$CONFIG" ] || CONFIG="/system/$partition/etc/fonts_customization.xml"
    if [ "$SAME_PARTITION" -eq 1 ]; then
      # system 只读取排除项，不把系统回退族扩展成替换目标。
      for config in "${FONT_DIR%/fonts}/etc/fonts.xml" "${FONT_DIR%/fonts}/etc/font_fallback.xml" "$CONFIG"; do
        [ -s "$config" ] || continue
        exclusions=$(LC_ALL=C awk -v mode=plan -v protect=1 -f "$MODPATH/font_families.awk" "$config") || abort "Cannot inspect $config"
        PLAN="$PLAN $exclusions"
      done
    elif [ -f "$CONFIG" ]; then
      PLAN=$(LC_ALL=C awk -v mode=plan -f "$MODPATH/font_families.awk" "$CONFIG") || abort "Cannot inspect $CONFIG"
    fi
    # 包内预置文件也会直接挂载，不能仅跳过下方生成步骤。
    for staged in "$MOD_FONT_DIR"/*.ttf "$MOD_FONT_DIR"/*.otf "$MOD_FONT_DIR"/*.ttc; do
      [ -f "$staged" ] || continue
      original="$FONT_DIR/${staged##*/}"
      [ -f "$original" ] || continue
      if ! rom_font_is_single "$original"; then
        ui_print "  -> 保留原厂字体 $original"
        # 仅当同名原厂文件不安全时，把西文母本暂存到挂载树外。
        case "$staged" in
          "$FONT_LATIN_REG") FONT_LATIN_REG="$MODPATH/.latin-regular.ttf"; mv -f "$staged" "$FONT_LATIN_REG" || abort "Cannot move $staged" ;;
          "$FONT_LATIN_ITAL") FONT_LATIN_ITAL="$MODPATH/.latin-italic.ttf"; mv -f "$staged" "$FONT_LATIN_ITAL" || abort "Cannot move $staged" ;;
          *) rm -f "$staged" || abort "Cannot remove $staged" ;;
        esac
      fi
    done
    for f in "$FONT_DIR"/*.ttf "$FONT_DIR"/*.otf; do
      if [ -f "$f" ]; then
        FNAME=${f##*/}
        case " $PLAN " in
          *" +$FNAME "*) ;;
          *) case "$FNAME" in
               Roboto*.ttf|GoogleSans*.ttf|ProductSans*.ttf|Sys*.ttf|Inter*.ttf|DroidSans*.ttf) ;;
               *) continue ;;
             esac ;;
        esac

        # 保留 system 预置母本，product/system_ext 则按整族计划统一替换。
        if [ "$SAME_PARTITION" -eq 1 ] && [ -f "$MOD_FONT_DIR/$FNAME" ]; then
          continue
        fi

        if ! rom_font_is_single "$f"; then
          ui_print "  -> 保留原厂字体 $f"
          continue
        fi
        mkdir -p "$MOD_FONT_DIR"
        chmod 0755 "$MOD_FONT_DIR" 2>/dev/null

        # 西文不按粗细选择 CJK 母本；BoldItalic 等复合名称优先保留斜体。
        TARGET_FONT="$FONT_LATIN_REG"
        case "$FNAME" in
          *[Ii][Tt][Aa][Ll][Ii][Cc]*) TARGET_FONT="$FONT_LATIN_ITAL" ;;
        esac
        # 只有大体积 Sys 字体按中文处理（大小是启发式判断）。
        case "$FNAME" in
          Sys*)
            size=$(stat -L -c %s "$f" 2>/dev/null) || continue
            if [ "$size" -ge 2097152 ]; then
              case "$(printf '%s' "$FNAME" | tr '[:upper:]' '[:lower:]')" in
                *bold*|*black*|*heavy*|*700*|*800*|*900*) TARGET_FONT="$FONT_700" ;;
                *light*|*300*) TARGET_FONT="$FONT_300" ;;
                *thin*|*200*) TARGET_FONT="$FONT_200" ;;
                *) TARGET_FONT="$FONT_400" ;;
              esac
            fi ;;
        esac

        # 同分区 (/system/fonts) 使用硬链接零体积替换；跨分区 (/product, /system_ext) 使用独立副本，避免 OverlayFS 跨挂载点共享 inode
        [ -s "$TARGET_FONT" ] || abort "Missing $TARGET_FONT"
        if [ "$SAME_PARTITION" -eq 1 ]; then
          ln "$TARGET_FONT" "$MOD_FONT_DIR/$FNAME" 2>/dev/null ||
            cp -f "$TARGET_FONT" "$MOD_FONT_DIR/$FNAME" || abort "Cannot replace $FNAME"
        else
          cp -f "$TARGET_FONT" "$MOD_FONT_DIR/$FNAME" || abort "Cannot replace $FNAME"
          ui_print "  -> 劫持 ${FONT_DIR}/${FNAME} ($(basename "$TARGET_FONT"))"
        fi
        chmod 0644 "$MOD_FONT_DIR/$FNAME" || abort "Cannot chmod $FNAME"

      fi
    done
  fi
done

rm -f "$MODPATH/.latin-regular.ttf" "$MODPATH/.latin-italic.ttf"

# 按最终挂载视图检查：模块母本优先，ROM 补字由 /system/fonts 提供。
FONT_MANIFEST="$MODPATH/.font-paths"
# ROM first, then module: font_families.awk indexes by basename, last path wins.
for f in /system/fonts/* "$MODPATH"/system/fonts/*; do
  [ ! -f "$f" ] || printf '%s\n' "$f"
done > "$FONT_MANIFEST" || abort "Cannot list fonts"
while IFS='|' read -r xml original; do
  echo "[$xml]" >> "$FONT_LOG"
  case "${xml##*/}" in
    fonts.xml|font_fallback.xml)
      LC_ALL=C awk -v mode=repair -v manifest="$FONT_MANIFEST" -v logpath="$FONT_LOG" \
        -f "$MODPATH/font_families.awk" "$xml" > "$xml.tmp" &&
        [ -s "$xml.tmp" ] && mv -f "$xml.tmp" "$xml" || abort "Cannot repair $xml" ;;
    *)
      # Never give OEM nodes to repair. Verify the exact insertion and its four faces.
      if [ -s "$FONT_200" ] && [ -s "$FONT_300" ] && [ -s "$FONT_400" ] && [ -s "$FONT_700" ] &&
         LC_ALL=C awk -v verify="$xml" -f "$MODPATH/vendor_family.awk" "$original"; then
        echo "Verified OEM: $original" >> "$FONT_LOG"
      else
        rm -f "$xml" || abort "Cannot discard $xml"
        echo "Skip OEM: $original (verification failed)" >> "$FONT_LOG"
      fi ;;
  esac
done < "$XML_LIST"
rm -f "$FONT_MANIFEST" "$XML_LIST"
while IFS= read -r line; do ui_print "  -> $line"; done < "$FONT_LOG"

# 修正 search_dirs.sh 与英文字体劫持在 customize.sh 中新创建目录/文件的 SELinux 上下文与权限：
# KernelSU 的 installer.sh 在执行 customize.sh 之前就已跑完默认 set_perm_recursive，
# 若不在此补跑，新生成的 $MODPATH/system/product/fonts/* 会残留 adb_data_file 标签并被 meta-overlayfs 原样带入 modules.img！
if type set_perm_recursive >/dev/null 2>&1; then
  set_perm_recursive "$MODPATH/system" 0 0 0755 0644
else
  chmod -R a+rX "$MODPATH/system" 2>/dev/null
  chcon -R u:object_r:system_file:s0 "$MODPATH/system" 2>/dev/null || true
fi

ui_print "- 英文字体智能劫持完成！"
# ==========================================

ui_print "- Welcome to MFGA!"