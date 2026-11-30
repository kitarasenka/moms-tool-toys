#!/bin/bash
# Собирает WifiMom.app и кладёт в /Applications (или ~/Applications, если нет прав).
# Приложение запускает wifimom.mjs из этой папки проекта тем node, что найден сейчас —
# после переезда проекта или смены версии node запустите скрипт снова.
#
# --out <папка>: релизная сборка (scripts/release.sh) — только собрать в <папку>, ничего не ставить.
# Скрипт, ui.html и готовый rf лежат внутри приложения (Resources/wifimom), node приложение ищет
# на том Mac, где запущено. MOM_UNIVERSAL=1 — бинарники arm64 + x86_64.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$HERE")"
OUT=
if [[ "${1:-}" == --out ]]; then
  [[ -n "${2:-}" ]] || { echo "использование: $0 [--out <папка>]" >&2; exit 2; }
  mkdir -p "$2"
  OUT="$(cd "$2" && pwd)"
fi

if [[ -z "$OUT" ]]; then
  NODE="$(command -v node || true)"
  [ -n "$NODE" ] || { echo "node не найден в PATH"; exit 1; }
  NODE="$(cd "$(dirname "$NODE")" && pwd -P)/$(basename "$NODE")"
  DEST=/Applications
  [ -w "$DEST" ] || DEST="$HOME/Applications"
  mkdir -p "$DEST"
  APP="$DEST/WifiMom.app"
fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# swiftc под текущий Mac или, при MOM_UNIVERSAL=1, общий бинарник arm64 + x86_64.
compile() {  # <исходник> <выход>
  if [[ -n "${MOM_UNIVERSAL:-}" ]]; then
    swiftc -O -target arm64-apple-macos13 "$1" -o "$2.arm64"
    swiftc -O -target x86_64-apple-macos13 "$1" -o "$2.x86_64"
    lipo -create "$2.arm64" "$2.x86_64" -output "$2"
    rm -f "$2.arm64" "$2.x86_64"
  else
    swiftc -O "$1" -o "$2"
  fi
}

echo "Сборка…"
B="$TMP/WifiMom.app/Contents"
mkdir -p "$B/MacOS" "$B/Resources"
compile "$HERE/main.swift" "$B/MacOS/WifiMom"

# Иконка: app/icon.png (1024×1024) → .icns
mkdir "$TMP/icon.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s "$HERE/icon.png" --out "$TMP/icon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$HERE/icon.png" --out "$TMP/icon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$TMP/icon.iconset" -o "$B/Resources/WifiMom.icns"

if [[ -n "$OUT" ]]; then
  R="$B/Resources/wifimom"
  mkdir -p "$R"
  cp "$ROOT/wifimom.mjs" "$ROOT/ui.html" "$ROOT/rf.swift" "$R/"
  compile "$ROOT/rf.swift" "$R/rf"
  PATHS=
else
  PATHS="  <key>WifimomNode</key><string>$NODE</string>
  <key>WifimomScript</key><string>$ROOT/wifimom.mjs</string>"
fi

cat > "$B/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>WifiMom</string>
  <key>CFBundleDisplayName</key><string>WifiMom</string>
  <key>CFBundleIdentifier</key><string>local.wifimom</string>
  <key>CFBundleExecutable</key><string>WifiMom</string>
  <key>CFBundleIconFile</key><string>WifiMom</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
$PATHS
</dict></plist>
EOF
codesign --force --deep -s - "$TMP/WifiMom.app" 2>/dev/null

if [[ -n "$OUT" ]]; then
  rm -rf "$OUT/WifiMom.app"
  mv "$TMP/WifiMom.app" "$OUT/WifiMom.app"
  echo "Готово: $OUT/WifiMom.app"
  exit 0
fi

# Старая сборка называлась wifimom.app — закрываем и её (bundle id тот же, данные WKWebView сохраняются).
if pgrep -ixq wifimom; then osascript -e 'quit app id "local.wifimom"' || true; sleep 1; fi
rm -rf "$DEST/wifimom.app" "$APP"
mv "$TMP/WifiMom.app" "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" >/dev/null 2>&1 || true
echo "Готово: $APP (node: $NODE)"
