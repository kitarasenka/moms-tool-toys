#!/bin/bash
# Установка Mom's Tool Toys одной командой, без Xcode и без сборки:
#
#   curl -fsSL https://raw.githubusercontent.com/kitarasenka/moms-tool-toys/main/get.sh | bash
#
# Скачивает последний релиз (MomsToolToys.zip, его собирает .github/workflows/release.yml),
# ставит все приложения в /Applications (или ~/Applications, если нет прав) и открывает лаунчер.
# Запущенные копии инструментов закрывает, настройки и данные не трогает.
#   MOM_ZIP_URL=…  другой архив (например, file:///…/dist/MomsToolToys.zip для проверки)
#   MOM_DEST=…     другая папка установки
#   MOM_NO_OPEN=1  не открывать лаунчер в конце
set -euo pipefail

URL="${MOM_ZIP_URL:-https://github.com/kitarasenka/moms-tool-toys/releases/latest/download/MomsToolToys.zip}"

lang="$(defaults read -g AppleLanguages 2>/dev/null | sed -n '2s/[^a-zA-Z]*\([a-z]*\).*/\1/p')"
say() {  # <русский> <english>
  if [[ "$lang" == ru ]]; then echo "$1"; else echo "$2"; fi
}

major="$(sw_vers -productVersion | cut -d. -f1)"
if (( major < 14 )); then
  say "Нужна macOS 14 Sonoma или новее (у вас $(sw_vers -productVersion))." \
      "macOS 14 Sonoma or later is required (you have $(sw_vers -productVersion))." >&2
  exit 1
fi

DEST="${MOM_DEST:-/Applications}"
[[ -w "$DEST" ]] || DEST="$HOME/Applications"
mkdir -p "$DEST"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

say "▸ Скачиваю Mom's Tool Toys…" "▸ Downloading Mom's Tool Toys…"
curl -fL --progress-bar "$URL" -o "$TMP/m.zip"
ditto -x -k "$TMP/m.zip" "$TMP/x"
shopt -s nullglob
apps=("$TMP"/x/*/*.app)
if (( ${#apps[@]} == 0 )); then
  say "В архиве нет приложений." "The archive contains no apps." >&2
  exit 1
fi

LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
for src in "${apps[@]}"; do
  name="$(basename "$src")"
  id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$src/Contents/Info.plist")"
  if pgrep -fq "$DEST/$name/Contents/MacOS/"; then
    osascript -e "quit app id \"$id\"" >/dev/null 2>&1 || true
    sleep 1
  fi
  # Старые имена: PerfMon.app (сейчас PerfMom), wifimom.app (сейчас WifiMom)
  case "$name" in
    PerfMom.app) rm -rf "$DEST/PerfMon.app" ;;
    WifiMom.app) rm -rf "$DEST/wifimom.app" ;;
  esac
  rm -rf "${DEST:?}/$name"
  ditto "$src" "$DEST/$name"
  # curl не ставит пометку «скачано из интернета», но снимаем её на случай, если она пришла иначе.
  xattr -dr com.apple.quarantine "$DEST/$name" 2>/dev/null || true
  "$LSREGISTER" -f "$DEST/$name" >/dev/null 2>&1 || true
  say "  ✓ $DEST/$name" "  ✓ $DEST/$name"
done

if [[ -n "${MOM_NO_OPEN:-}" ]]; then
  say "✓ Готово." "✓ Done."
else
  say "✓ Готово. Открываю Mom's Tool Toys…" "✓ Done. Opening Mom's Tool Toys…"
  open "$DEST/Mom's Tool Toys.app" 2>/dev/null || true
fi
