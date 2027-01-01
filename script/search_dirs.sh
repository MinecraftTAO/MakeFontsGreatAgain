#!/system/bin/sh
. "$MODPATH/lang/lang.sh"
ui_print "$SEARCH_FONTS"
XML_LIST="$MODPATH/.generated-xml"
FONT_LOG="$MODPATH/font-families.log"
: > "$XML_LIST" || abort "Cannot create XML list"
: > "$FONT_LOG" || abort "Cannot create font log"

# Only these basenames have a known installation policy. Never glob font*.xml.
search_and_copy() {
  local dir="$1" dest="$MODPATH/system/$2" name src xml
  for name in fonts.xml font_fallback.xml fonts_base.xml fonts_ule.xml flyme_font_fallback.xml flyme_fallback.xml; do
    src="$dir/$name"
    [ -f "$src" ] || continue
    mkdir -p "$dest" || abort "Cannot create $dest"
    xml="$dest/$name"
    case "$name" in
      fonts.xml|font_fallback.xml)
        cp -f "$MODPATH/$name" "$xml" || abort "Cannot install $name" ;;
      *)
        if ! LC_ALL=C awk -f "$MODPATH/vendor_family.awk" "$src" > "$xml.tmp" || [ ! -s "$xml.tmp" ]; then
          rm -f "$xml.tmp"
          echo "Skip OEM: $src (unsupported, already patched or no primary zh-Hans)" >> "$FONT_LOG"
          continue
        fi
        mv -f "$xml.tmp" "$xml" || abort "Cannot install $name" ;;
    esac
    printf '%s|%s\n' "$xml" "$src" >> "$XML_LIST" || abort "Cannot record $name"
  done
}
search_and_copy "/system/system_ext/etc" "system_ext/etc"
search_and_copy "/system/product/etc" "product/etc"
search_and_copy "/system/etc" "etc"
ui_print "$FONTS_DONE"
