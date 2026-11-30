#!/bin/bash
# Загружает в GitHub Actions секреты подписи и нотаризации для .github/workflows/release.yml.
# Запускать самому в Терминале — пароли вводятся здесь и уходят только в GitHub (gh secret set),
# на экран и в файлы не попадают.
#
#   scripts/set-signing-secrets.sh ~/Desktop/DeveloperID.p12
#
# Что нужно заранее:
#   1. Сертификат «Developer ID Application» (Xcode → Settings → Accounts → Manage Certificates → + ).
#   2. Экспорт в .p12: «Связка ключей» → Мои сертификаты → «Developer ID Application: …» → Экспортировать,
#      задать пароль.
#   3. Пароль приложения для нотаризации: account.apple.com → Вход и безопасность → Пароли приложений.
#   4. gh, вошедший в GitHub с правом на репозиторий (gh auth login).
set -euo pipefail

P12="${1:-}"
[[ -f "$P12" ]] || { echo "использование: $0 <путь к .p12 с сертификатом Developer ID Application>" >&2; exit 2; }
REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"

# P12_PASSWORD_FILE=<файл> — взять пароль от .p12 оттуда, а не спрашивать.
if [[ -n "${P12_PASSWORD_FILE:-}" ]]; then
  P12_PASSWORD="$(cat "$P12_PASSWORD_FILE")"
else
  read -r -s -p "Пароль от .p12: " P12_PASSWORD; echo
fi

# Проверяем .p12 во временной связке ключей: пароль верный и внутри именно Developer ID Application с ключом.
TMP="$(mktemp -d)"; chmod 700 "$TMP"
KC="$TMP/check.keychain-db"
KC_PASSWORD="$(uuidgen)"
cleanup() { security delete-keychain "$KC" 2>/dev/null || true; rm -rf "$TMP"; }
trap cleanup EXIT
security create-keychain -p "$KC_PASSWORD" "$KC"
security unlock-keychain -p "$KC_PASSWORD" "$KC"
if ! security import "$P12" -k "$KC" -P "$P12_PASSWORD" -T /usr/bin/codesign >/dev/null 2>&1; then
  echo "✗ Не открывается .p12 — неверный пароль или файл повреждён." >&2; exit 1
fi
NAME="$(security find-identity -v -p codesigning "$KC" | awk -F'"' '/"Developer ID Application:/ { print $2; exit }')"
[[ -n "$NAME" ]] || { echo "✗ В .p12 нет «Developer ID Application» с закрытым ключом." >&2; exit 1; }
TEAM_ID="$(sed -n 's/.*(\([A-Z0-9]\{10\}\))$/\1/p' <<<"$NAME")"
echo "✓ $NAME"

read -r -p "Apple ID аккаунта разработчика: " APPLE_ID
[[ -n "$TEAM_ID" ]] || read -r -p "Team ID (10 символов): " TEAM_ID
read -r -s -p "Пароль приложения для нотаризации (xxxx-xxxx-xxxx-xxxx): " NOTARY_PASSWORD; echo

echo "▸ Проверяю вход в службу нотаризации…"
if ! xcrun notarytool history --apple-id "$APPLE_ID" --team-id "$TEAM_ID" --password "$NOTARY_PASSWORD" >/dev/null 2>&1; then
  echo "✗ Apple не приняла Apple ID / Team ID / пароль приложения." >&2; exit 1
fi
echo "✓ Нотаризация доступна (Team ID $TEAM_ID)"

echo "▸ Загружаю секреты в $REPO…"
base64 -i "$P12" | gh secret set DEVELOPER_ID_P12 -R "$REPO"
printf '%s' "$P12_PASSWORD"    | gh secret set DEVELOPER_ID_P12_PASSWORD -R "$REPO"
printf '%s' "$APPLE_ID"        | gh secret set NOTARY_APPLE_ID -R "$REPO"
printf '%s' "$TEAM_ID"         | gh secret set NOTARY_TEAM_ID -R "$REPO"
printf '%s' "$NOTARY_PASSWORD" | gh secret set NOTARY_PASSWORD -R "$REPO"
gh secret list -R "$REPO"
echo
echo "✓ Готово. Следующий релиз (Actions → Release → Run workflow) будет подписан и нотаризован."
echo "  .p12 больше не нужен в открытом виде — удалите его или уберите в надёжное место."
