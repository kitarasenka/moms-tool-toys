#!/bin/zsh
# Собирает PerfMom.app в ./build и подписывает ad-hoc подписью.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "▸ Сборка (release)…"
# MOM_UNIVERSAL=1 (scripts/release.sh) — общий бинарник arm64 + x86_64 для любых Mac.
ARCHS=()
[[ -n "${MOM_UNIVERSAL:-}" ]] && ARCHS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCHS[@]}"
BIN="$(swift build -c release "${ARCHS[@]}" --show-bin-path)"

APP="build/PerfMom.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/PerfMom" "$APP/Contents/MacOS/PerfMom"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Переводы: Resources/<язык>.lproj (Localizable.strings, .stringsdict, InfoPlist.strings); язык выбирает macOS.
cp -R Resources/*.lproj "$APP/Contents/Resources/"

echo "▸ Иконка…"
# Resources/AppIcon.png (1024×1024) → AppIcon.icns
TMP=$(mktemp -d)
ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
    sips -z $s $s Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    d=$((s * 2))
    sips -z $d $d Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$TMP"

codesign --force --sign - "$APP" >/dev/null
echo "✓ Готово: $APP"
echo "  Запуск: open $APP"
