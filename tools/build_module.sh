#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

UPSTREAM_REPO="${UPSTREAM_REPO:-Numbersf/MakeFontsGreatAgain}"
UPSTREAM_TAG="${UPSTREAM_TAG:-}"
UPSTREAM_ZIP="${UPSTREAM_ZIP:-}"
FONT_ASSETS_REPO="${FONT_ASSETS_REPO:-MinecraftTAO/MakeFontsGreatAgain}"
FONT_ASSETS_TAG="${FONT_ASSETS_TAG:-font-assets}"
VERSION_OVERRIDE="${VERSION_OVERRIDE:-}"
VERSION_CODE_OVERRIDE="${VERSION_CODE_OVERRIDE:-}"
TOKEN="${GITHUB_TOKEN:-${GH_TOKEN:-}}"

CUSTOM_FONTS_DIR="$ROOT_DIR/custom_fonts"
CACHE_DIR="$ROOT_DIR/.build-cache"
DIST_DIR="$ROOT_DIR/dist"

REQUIRED_FONTS=(
  "200.ttf"
  "300.ttf"
  "400.ttf"
  "700.ttf"
  "Roboto-Regular.ttf"
  "Roboto-Italic.ttf"
  "DroidSansMono.ttf"
)

RUNTIME_SCRIPTS=(
  "action.sh"
  "customize.sh"
  "font_families.awk"
  "vendor_family.awk"
  "font_guard.sh"
  "post-fs-data.sh"
  "recolor_glyph.sh"
  "search_dirs.sh"
  "service.sh"
  "unicode_filter.sh"
  "uninstall.sh"
)

ROOT_FILES=(
  "sepolicy.rule"
  "fonts.xml"
  "banner.png"
  "LICENSES.md"
  "README.md"
  "README-en.md"
)

log() {
  printf '[build] %s\n' "$*"
}

die() {
  printf '[build] ERROR: %s\n' "$*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"
}

api_get() {
  local url="$1"
  if [[ -n "$TOKEN" ]]; then
    curl -fsSL --retry 3 --retry-delay 2 \
      -H "Accept: application/vnd.github+json" \
      -H "Authorization: Bearer $TOKEN" \
      "$url"
  else
    curl -fsSL --retry 3 --retry-delay 2 \
      -H "Accept: application/vnd.github+json" \
      "$url"
  fi
}

download_file() {
  local url="$1"
  local dest="$2"
  local tmp="${dest}.tmp.$$"
  mkdir -p "$(dirname "$dest")"
  log "Downloading $(basename "$dest") <- $url"
  if ! curl -fL --retry 3 --retry-delay 2 -o "$tmp" "$url"; then
    rm -f "$tmp"
    die "Failed to download $url"
  fi
  mv -f "$tmp" "$dest"
}

require_cmd curl
require_cmd python3
python3 -c 'import fontTools.ttLib' || die "Install fonttools: python3 -m pip install fonttools"

[[ -f "$ROOT_DIR/module.prop" ]] || die "module.prop not found in $ROOT_DIR"

MOD_ID="$(sed -n 's/^id=//p' "$ROOT_DIR/module.prop" | head -n 1 | tr -d '\r')"
VERSION="${VERSION_OVERRIDE:-$(sed -n 's/^version=//p' "$ROOT_DIR/module.prop" | head -n 1 | tr -d '\r')}"
VERSION_CODE="${VERSION_CODE_OVERRIDE:-$(sed -n 's/^versionCode=//p' "$ROOT_DIR/module.prop" | head -n 1 | tr -d '\r')}"

[[ -n "$MOD_ID" ]] || die "Cannot read id from module.prop"
[[ -n "$VERSION" ]] || die "Cannot read version from module.prop"
[[ "$VERSION_CODE" =~ ^[0-9]+$ ]] || die "Invalid versionCode: $VERSION_CODE"

log "Module: $MOD_ID | version=$VERSION | versionCode=$VERSION_CODE"

# 1. Ensure 7 custom fonts exist in custom_fonts/ (download missing ones from font-assets release)
mkdir -p "$CUSTOM_FONTS_DIR" "$CACHE_DIR" "$DIST_DIR"
for font in "${REQUIRED_FONTS[@]}"; do
  dest="$CUSTOM_FONTS_DIR/$font"
  if [[ -s "$dest" ]]; then
    log "Using cached custom font: custom_fonts/$font"
  else
    url="https://github.com/${FONT_ASSETS_REPO}/releases/download/${FONT_ASSETS_TAG}/${font}"
    download_file "$url" "$dest"
  fi
done

# 2. Obtain upstream MFGA-*.zip base package
UPSTREAM_ASSET_NAME=""
if [[ -n "$UPSTREAM_ZIP" ]]; then
  [[ -f "$UPSTREAM_ZIP" ]] || die "Specified UPSTREAM_ZIP does not exist: $UPSTREAM_ZIP"
  UPSTREAM_ASSET_NAME="$(basename "$UPSTREAM_ZIP")"
  log "Using local upstream base: $UPSTREAM_ZIP"
else
  if [[ -n "$UPSTREAM_TAG" ]]; then
    api_url="https://api.github.com/repos/${UPSTREAM_REPO}/releases/tags/${UPSTREAM_TAG}"
  else
    api_url="https://api.github.com/repos/${UPSTREAM_REPO}/releases?per_page=10"
  fi
  log "Querying upstream release from $UPSTREAM_REPO..."
  release_json="$(api_get "$api_url")"
  read -r UPSTREAM_RESOLVED_TAG UPSTREAM_ASSET_NAME UPSTREAM_DOWNLOAD_URL < <(
    python3 -c '
import json, sys
data = json.load(sys.stdin)
releases = [data] if isinstance(data, dict) else data
for rel in releases:
    if rel.get("draft"):
        continue
    assets = rel.get("assets", [])
    chosen = None
    for a in assets:
        n = a.get("name", "")
        if n.startswith("MFGA-") and not n.startswith("MFGA-SELFUSE-") and n.endswith(".zip"):
            chosen = a
            break
    if not chosen:
        for a in assets:
            n = a.get("name", "")
            if n.startswith("MFGA-") and n.endswith(".zip"):
                chosen = a
                break
    if chosen:
        print(rel["tag_name"], chosen["name"], chosen["browser_download_url"])
        sys.exit(0)
sys.exit(1)
' <<< "$release_json"
  ) || die "Could not find a valid MFGA-*.zip release asset in $UPSTREAM_REPO"

  UPSTREAM_ZIP="$CACHE_DIR/$UPSTREAM_ASSET_NAME"
  if [[ -s "$UPSTREAM_ZIP" ]]; then
    log "Using cached upstream base: .build-cache/$UPSTREAM_ASSET_NAME (tag: $UPSTREAM_RESOLVED_TAG)"
  else
    download_file "$UPSTREAM_DOWNLOAD_URL" "$UPSTREAM_ZIP"
  fi
fi

# 3. Stage & assemble module
STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mfga-build.XXXXXX")"
trap 'rm -rf "$STAGE_DIR"' EXIT

log "Extracting upstream base $UPSTREAM_ASSET_NAME..."
python3 -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$UPSTREAM_ZIP" "$STAGE_DIR"

# Do not ship the obsolete XML policy inherited from older MFGA releases.
rm -f "$STAGE_DIR/fonts_list.yaml"

# Copy module.prop with resolved version / versionCode
python3 - "$ROOT_DIR/module.prop" "$STAGE_DIR/module.prop" "$VERSION" "$VERSION_CODE" <<'PY'
import re, sys
src, dst, ver, vcode = sys.argv[1:5]
text = open(src, "r", encoding="utf-8").read()
text = re.sub(r"(?m)^version=.*$", f"version={ver}", text)
text = re.sub(r"(?m)^versionCode=.*$", f"versionCode={vcode}", text)
with open(dst, "w", encoding="utf-8", newline="\n") as f:
    f.write(text)
PY

# Overwrite root config & docs from this branch
for f in "${ROOT_FILES[@]}"; do
  [[ -f "$ROOT_DIR/$f" ]] || die "Missing expected repo file: $f"
  cp -f "$ROOT_DIR/$f" "$STAGE_DIR/$f"
done

# Overwrite runtime shell scripts from script/
for s in "${RUNTIME_SCRIPTS[@]}"; do
  [[ -f "$ROOT_DIR/script/$s" ]] || die "Missing expected script: script/$s"
  cp -f "$ROOT_DIR/script/$s" "$STAGE_DIR/$s"
  chmod 0755 "$STAGE_DIR/$s"
done

# Replace lang/ and webroot/ cleanly from this branch
rm -rf "$STAGE_DIR/lang" "$STAGE_DIR/webroot"
cp -a "$ROOT_DIR/lang" "$STAGE_DIR/lang"
cp -a "$ROOT_DIR/webroot" "$STAGE_DIR/webroot"

# Sync branch-tracked supplementary fonts (NotoSansPro, Unicode16/17/18-new, ZUno-Number)
mkdir -p "$STAGE_DIR/system/fonts"
for f in "$ROOT_DIR"/fonts/*.ttf "$ROOT_DIR"/fonts/*.otf; do
  [[ -f "$f" ]] && cp -f "$f" "$STAGE_DIR/system/fonts/$(basename "$f")"
done

# Replace upstream main weight fonts (100..900.ttf) with our 7 LXGW WenKai Mono Nerd fonts
for w in 100 200 300 400 500 600 700 800 900; do
  rm -f "$STAGE_DIR/system/fonts/${w}.ttf"
done

for font in "${REQUIRED_FONTS[@]}"; do
  cp -f "$CUSTOM_FONTS_DIR/$font" "$STAGE_DIR/system/fonts/$font"
done

# Never ship static clones, including copies inherited from the upstream ZIP.
rm -f "$STAGE_DIR/system/fonts/"{RobotoFlex-Regular,SysFont-Regular,SysSans-En-Regular}.ttf

# Generate the modern config independently of the upstream base. Static faces
# need no supportedAxes on either API; allow a dedicated modern source later.
if [[ -f "$ROOT_DIR/font_fallback.xml" ]]; then
  cp -f "$ROOT_DIR/font_fallback.xml" "$STAGE_DIR/font_fallback.xml"
else
  cp -f "$STAGE_DIR/fonts.xml" "$STAGE_DIR/font_fallback.xml"
fi
python3 tools/check_fonts.py "$STAGE_DIR"

# Ensure sane permissions on binaries & fonts
if [[ -d "$STAGE_DIR/bin" ]]; then
  chmod 0755 "$STAGE_DIR"/bin/* 2>/dev/null || true
fi
chmod 0644 "$STAGE_DIR"/system/fonts/* 2>/dev/null || true

# 4. Pack final flashable zip into dist/
OUT_NAME="${MOD_ID}-${VERSION}.zip"
OUT_ZIP="$DIST_DIR/$OUT_NAME"
TMP_ZIP="$DIST_DIR/.${OUT_NAME}.tmp.$$"
rm -f "$TMP_ZIP"

log "Packing $OUT_NAME..."
if command -v zip >/dev/null 2>&1; then
  (cd "$STAGE_DIR" && zip -q -r -6 "$TMP_ZIP" .)
else
  python3 - "$STAGE_DIR" "$TMP_ZIP" <<'PY'
import os, stat, sys, zipfile

stage, out_zip = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out_zip, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
    for root, dirs, files in os.walk(stage):
        dirs.sort()
        files.sort()
        for name in files:
            full = os.path.join(root, name)
            rel = os.path.relpath(full, stage)
            st = os.lstat(full)
            zi = zipfile.ZipInfo.from_file(full, rel)
            zi.compress_type = zipfile.ZIP_DEFLATED
            zi.external_attr = (st.st_mode & 0xFFFF) << 16
            with open(full, "rb") as f:
                zf.writestr(zi, f.read(), compress_type=zipfile.ZIP_DEFLATED, compresslevel=6)
PY
fi

mv -f "$TMP_ZIP" "$OUT_ZIP"

SIZE_HUMAN="$(du -h "$OUT_ZIP" | awk '{print $1}')"
SHA256="$(sha256sum "$OUT_ZIP" | awk '{print $1}')"
log "Done: $OUT_ZIP ($SIZE_HUMAN)"
log "SHA256: $SHA256"

# Emit metadata for GitHub Actions if running in CI
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  {
    echo "zip_path=$OUT_ZIP"
    echo "zip_name=$OUT_NAME"
    echo "version=$VERSION"
    echo "version_code=$VERSION_CODE"
    echo "upstream_asset=$UPSTREAM_ASSET_NAME"
    echo "sha256=$SHA256"
  } >> "$GITHUB_OUTPUT"
fi
