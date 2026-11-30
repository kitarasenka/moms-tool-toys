#!/bin/zsh
# Собирает ClipMom.app в ./build и подписывает локальным сертификатом (Scripts/signing_identity.sh).
set -euo pipefail
cd "$(dirname "$0")/.."

echo "▸ Сборка (release)…"
# MOM_UNIVERSAL=1 (scripts/release.sh) — общий бинарник arm64 + x86_64 для любых Mac.
ARCHS=()
[[ -n "${MOM_UNIVERSAL:-}" ]] && ARCHS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCHS[@]}"
BIN="$(swift build -c release "${ARCHS[@]}" --show-bin-path)"

APP="build/ClipMom.app"
# Прежние сборки подписывались ad-hoc с требованием только по bundle id — такое требование подходит и подделке.
# Выданные под него разрешения сбросим один раз после подписи сертификатом (см. ниже).
WEAK='designated => identifier "local.clipmom"'
MIGRATED=".build/.tcc-cert-migrated"
LEGACY=0
for old in "$APP" "/Applications/ClipMom.app" "$HOME/Applications/ClipMom.app"; do
    [[ -d "$old" && "$(codesign -d -r- "$old" 2>/dev/null | grep designated)" == "$WEAK" ]] && LEGACY=1
done
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/ClipMom" "$APP/Contents/MacOS/ClipMom"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Переводы: Resources/<язык>.lproj (ключ — русский текст); язык выбирает macOS.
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

# Подпись локальным сертификатом: требование = bundle id + хеш сертификата. Оно одинаково у всех сборок
# (разрешения переживают пересборку), а подделать его без закрытого ключа из связки ключей нельзя.
# Не вышло создать сертификат — ad-hoc с требованием по умолчанию (cdhash): безопасно, но после каждой
# пересборки разрешения придётся выдавать заново.
# MOM_RELEASE=1 (scripts/release.sh): локальный сертификат не создаём — релиз переподписывается Developer ID
# или остаётся ad-hoc (требование по cdhash, подделать его нельзя).
if [[ -n "${MOM_RELEASE:-}" ]]; then
    codesign --force --sign - "$APP" >/dev/null
elif ID="$(Scripts/signing_identity.sh)"; then
    codesign --force --sign "$ID" "$APP" >/dev/null
    if [[ $LEGACY == 1 && ! -e "$MIGRATED" ]]; then
        tccutil reset All local.clipmom >/dev/null 2>&1 || true
        touch "$MIGRATED"
        echo "▸ Разрешения ClipMom сброшены (подпись сменилась на сертификат). Поставьте эту сборку (./install.sh или копией в /Applications), запустите и выдайте разрешения заново — старой копии их не давайте."
    fi
else
    echo "⚠️  Сертификат подписи недоступен — подписываю ad-hoc; разрешения не переживут следующую пересборку." >&2
    codesign --force --sign - "$APP" >/dev/null
fi
echo "✓ Готово: $APP"
echo "  Запуск: open $APP"
