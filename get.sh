#!/bin/bash
# Установка Mom's Tool Toys одной командой, без Xcode и без сборки:
#
#   curl -fsSL https://raw.githubusercontent.com/kitarasenka/moms-tool-toys/main/get.sh | bash
#
# Скачивает последний релиз (MomsToolToys.zip, его собирает .github/workflows/release.yml), ставит
# лаунчер в /Applications (или ~/Applications, если нет прав) и открывает его. Все программы лежат внутри
# лаунчера: какие из них положить в «Программы», выбирается в его окне. Настройки и данные не трогает.
#   MOM_ZIP_URL=…  другой архив (например, file:///…/dist/MomsToolToys.zip для проверки)
#   MOM_DEST=…     другая папка установки
#   MOM_NO_OPEN=1  не открывать лаунчер в конце
set -euo pipefail

URL="${MOM_ZIP_URL:-https://github.com/kitarasenka/moms-tool-toys/releases/latest/download/MomsToolToys.zip}"
NAME="Mom's Tool Toys.app"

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
if [[ ! -d "$TMP/x/$NAME" ]]; then
  say "В архиве нет $NAME." "The archive has no $NAME." >&2
  exit 1
fi

if pgrep -fq "$DEST/$NAME/Contents/MacOS/"; then
  osascript -e 'quit app id "local.momstooltoys"' >/dev/null 2>&1 || true
  sleep 1
fi
rm -rf "${DEST:?}/$NAME"
ditto "$TMP/x/$NAME" "$DEST/$NAME"
# curl не ставит пометку «скачано из интернета», но снимаем её на случай, если она пришла иначе.
xattr -dr com.apple.quarantine "$DEST/$NAME" 2>/dev/null || true
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -f "$DEST/$NAME" >/dev/null 2>&1 || true
say "  ✓ $DEST/$NAME" "  ✓ $DEST/$NAME"

if [[ -n "${MOM_NO_OPEN:-}" ]]; then
  say "✓ Готово." "✓ Done."
else
  say "✓ Готово. Открываю Mom's Tool Toys — в нём выберите, какие программы положить в «Программы»." \
      "✓ Done. Opening Mom's Tool Toys — choose there which apps to put into Applications."
  open "$DEST/$NAME" 2>/dev/null || true
fi
