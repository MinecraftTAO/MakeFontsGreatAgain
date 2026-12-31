SKIPUNZIP=0
. "$MODPATH/lang/lang.sh"

# 自动清理旧版模块 ID，方便老用户直接覆盖升级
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
    if [ "$SAME_PARTITION" -eq 0 ] && [ -f "$CONFIG" ]; then
      PLAN=$(LC_ALL=C awk -v mode=plan -f "$MODPATH/font_families.awk" "$CONFIG") || abort "Cannot inspect $CONFIG"
    fi
    for f in "$FONT_DIR"/*.ttf "$FONT_DIR"/*.otf; do
      if [ -f "$f" ]; then
        FNAME=${f##*/}
        case " $PLAN " in
          *" -$FNAME "*) continue ;;
          *" +$FNAME "*) ;;
          *) case "$FNAME" in
               Roboto*.ttf|GoogleSans*.ttf|ProductSans*.ttf|Sys*.ttf|Inter*.ttf|DroidSans*.ttf) ;;
               *) continue ;;
             esac ;;
        esac
        case "$FNAME" in *[Cc][Ll][Oo][Cc][Kk]*) continue ;; esac

        # 保留 system 预置母本，product/system_ext 则按整族计划统一替换。
        if [ "$SAME_PARTITION" -eq 1 ] && [ -f "$MOD_FONT_DIR/$FNAME" ]; then
          continue
        fi

        mkdir -p "$MOD_FONT_DIR"
        chmod 0755 "$MOD_FONT_DIR" 2>/dev/null

        # 智能字重与字形匹配
        TARGET_FONT="$FONT_400" # 默认使用 400 常规体兜底

        # 利用 grep 忽略大小写智能分析文件名，赋予正确的粗细/斜体
        if echo "$FNAME" | grep -qiE "bold|black|heavy|700|800|900"; then
          [ -f "$FONT_700" ] && TARGET_FONT="$FONT_700"
        elif echo "$FNAME" | grep -qiE "light|300"; then
          [ -f "$FONT_300" ] && TARGET_FONT="$FONT_300"
        elif echo "$FNAME" | grep -qiE "thin|200"; then
          [ -f "$FONT_200" ] && TARGET_FONT="$FONT_200"
        elif echo "$FNAME" | grep -qi "italic"; then
          # 斜体优先使用西文斜体母本（无 CJK，中文仍走系统回退链保持正常字重）
          if [ -f "$FONT_LATIN_ITAL" ]; then
            TARGET_FONT="$FONT_LATIN_ITAL"
          elif [ -f "$FONT_400" ]; then
            TARGET_FONT="$FONT_400"
          fi
        elif echo "$FNAME" | grep -qiE "^(GoogleSans|ProductSans|InterVariable)"; then
          # GoogleSans / GoogleSansFlex / ProductSans（Pixel / PixelOS / AOSP fonts_customization.xml）：
          # 优先使用轻量西文母本（~241KB，无 CJK 与 U+E000 冲突），英文走霞鹜文楷，中文按回退链正常区分 200/300/400/700 字重
          if [ -f "$FONT_LATIN_REG" ]; then
            TARGET_FONT="$FONT_LATIN_REG"
          elif [ -f "$FONT_400" ]; then
            TARGET_FONT="$FONT_400"
          fi
        elif echo "$FNAME" | grep -qiE "medium|500|600"; then
          # 遇到中粗体（Medium），因为霞鹜文楷没有 500.ttf，这里回退到常规的 400 渲染
          [ -f "$FONT_400" ] && TARGET_FONT="$FONT_400"
        fi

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

# 按最终挂载视图检查：模块母本优先，ROM 补字由 /system/fonts 提供。
FONT_MANIFEST="$MODPATH/.font-paths"
FONT_LOG="$MODPATH/font-families.log"
: > "$FONT_LOG" || abort "Cannot create font log"
for f in /system/fonts/* "$MODPATH"/system/fonts/*; do
  [ ! -f "$f" ] || printf '%s\n' "$f"
done > "$FONT_MANIFEST" || abort "Cannot list fonts"
for etc in "$MODPATH/system/etc" "$MODPATH/system/product/etc" "$MODPATH/system/system_ext/etc"; do
  for xml in "$etc/fonts.xml" "$etc/font_fallback.xml"; do
    [ -f "$xml" ] || continue
    echo "[$xml]" >> "$FONT_LOG"
    LC_ALL=C awk -v mode=repair -v manifest="$FONT_MANIFEST" -v logpath="$FONT_LOG" \
      -f "$MODPATH/font_families.awk" "$xml" > "$xml.tmp" &&
      [ -s "$xml.tmp" ] && mv -f "$xml.tmp" "$xml" || abort "Cannot repair $xml"
  done
done
rm -f "$FONT_MANIFEST"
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