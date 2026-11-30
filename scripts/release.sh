#!/bin/bash
# Релиз: собирает все инструменты и лаунчер (arm64 + x86_64) в dist/MomsToolToys/, подписывает их
# сертификатом Developer ID и нотаризует, если есть чем, и упаковывает dist/MomsToolToys.zip —
# этот архив скачивает и ставит ./get.sh. На GitHub его собирает .github/workflows/release.yml.
#
#   scripts/release.sh            подпись: MOM_SIGN_ID или первый «Developer ID Application» в связке
#                                 ключей; если сертификата нет — ad-hoc (работает, но без нотаризации)
#   scripts/release.sh --native   только под этот Mac — быстрее, для проверки
#
# Переменные:
#   MOM_VERSION=1.2.0             версия в Info.plist всех приложений (иначе остаётся как в исходниках)
#   MOM_SIGN_ID="Developer ID Application: Имя (TEAMID)"
#   MOM_NOTARY_PROFILE=moms-notary     нотаризация: профиль из `xcrun notarytool store-credentials`
#   NOTARY_APPLE_ID, NOTARY_TEAM_ID, NOTARY_PASSWORD   то же без профиля (секреты GitHub Actions)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
STAGE="$DIST/MomsToolToys"
ZIP="$DIST/MomsToolToys.zip"

export MOM_RELEASE=1   # keymom/clipmom: без локального сертификата, подпись ниже
if [[ "${1:-}" == --native ]]; then unset MOM_UNIVERSAL; else export MOM_UNIVERSAL=1; fi

step() { printf '\n▸ %s\n' "$*"; }

rm -rf "$DIST"
mkdir -p "$STAGE"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# ---------- Сборка ----------
step WifiMom
"$ROOT/wifimom/app/install.sh" --out "$STAGE"

for spec in perfmom:PerfMom cleanermom:CleanerMom diskmom:DiskMom privacymom:PrivacyMom \
            batterymom:BatteryMom clipmom:ClipMom helpmom:HelpMom safetymom:SafetyMom \
            keymom:KeyMom desktopmom:DesktopMom timemom:TimeMom; do
  dir="${spec%%:*}" app="${spec#*:}"
  step "$app"
  "$ROOT/$dir/Scripts/build_app.sh"
  ditto "$ROOT/$dir/build/$app.app" "$STAGE/$app.app"
done

step "Mom's Tool Toys"
"$ROOT/launcher/install.sh" --out "$STAGE"

# ---------- Версия ----------
if [[ -n "${MOM_VERSION:-}" ]]; then
  V="${MOM_VERSION#v}"
  [[ "$V" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] || { echo "✗ Версия должна быть вида 1.2.3: $MOM_VERSION" >&2; exit 2; }
  step "Версия $V"
  for app in "$STAGE"/*.app; do
    plist="$app/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $V" "$plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $V" "$plist" 2>/dev/null \
      || /usr/libexec/PlistBuddy -c "Add :CFBundleVersion string $V" "$plist"
  done
fi

# ---------- Подпись ----------
ID="${MOM_SIGN_ID:-$(security find-identity -v -p codesigning 2>/dev/null \
  | awk -F'"' '/"Developer ID Application:/ { print $2; exit }')}"

# Hardened runtime запрещает слать Apple Events без этого права. Нужно тем, кто управляет другими
# приложениями: PerfMom (System Events), CleanerMom, HelpMom (loginwindow), PrivacyMom (osascript).
ENT="$TMP/apple-events.entitlements"
cat > "$ENT" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>com.apple.security.automation.apple-events</key><true/>
</dict></plist>
PLIST

sign_app() {
  local app="$1" f
  local opts=(--force --sign "${ID:--}")
  [[ -n "$ID" ]] && opts+=(--options runtime --timestamp)
  local ent=()
  case "$(basename "$app" .app)" in
    PerfMom|CleanerMom|HelpMom|PrivacyMom) ent=(--entitlements "$ENT") ;;
  esac
  # Вложенные исполняемые файлы (rf внутри WifiMom) подписываются раньше самого приложения.
  while IFS= read -r -d '' f; do
    if file -b "$f" | grep -q Mach-O; then codesign "${opts[@]}" "$f"; fi
  done < <(find "$app/Contents/Resources" -type f -perm +111 -print0)
  codesign "${opts[@]}" ${ent[@]+"${ent[@]}"} "$app"
  codesign --verify --strict "$app"
}

if [[ -n "$ID" ]]; then step "Подпись: $ID"; else step "Подпись: ad-hoc (сертификата Developer ID нет)"; fi
for app in "$STAGE"/*.app; do sign_app "$app"; done

# ---------- Нотаризация ----------
NOTARIZED=no
if [[ -n "${MOM_NOTARY_PROFILE:-}" ]]; then
  NOTARY=(--keychain-profile "$MOM_NOTARY_PROFILE")
elif [[ -n "${NOTARY_APPLE_ID:-}" && -n "${NOTARY_TEAM_ID:-}" && -n "${NOTARY_PASSWORD:-}" ]]; then
  NOTARY=(--apple-id "$NOTARY_APPLE_ID" --team-id "$NOTARY_TEAM_ID" --password "$NOTARY_PASSWORD")
else
  NOTARY=()
fi
if [[ -n "$ID" && -n "${NOTARY[*]-}" ]]; then
  step "Нотаризация (обычно 2–10 минут)…"
  ditto -c -k --keepParent "$STAGE" "$TMP/notarize.zip"
  result="$(xcrun notarytool submit "$TMP/notarize.zip" "${NOTARY[@]}" --wait --output-format json)"
  status="$(plutil -extract status raw -o - - <<<"$result" 2>/dev/null || true)"
  if [[ "$status" != Accepted ]]; then
    echo "$result" >&2
    sub="$(plutil -extract id raw -o - - <<<"$result" 2>/dev/null || true)"
    [[ -n "$sub" ]] && xcrun notarytool log "$sub" "${NOTARY[@]}" >&2 || true
    echo "✗ Нотаризация не прошла: ${status:-ошибка}" >&2
    exit 1
  fi
  for app in "$STAGE"/*.app; do xcrun stapler staple -q "$app"; done
  NOTARIZED=yes
elif [[ -n "$ID" ]]; then
  echo "  (нотаризация пропущена: нет MOM_NOTARY_PROFILE или NOTARY_*)"
fi

# ---------- Архив ----------
step "Архив"
ditto -c -k --keepParent "$STAGE" "$ZIP"
(cd "$DIST" && shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256")

echo
echo "✓ $ZIP ($(du -h "$ZIP" | cut -f1 | tr -d ' '), приложений: $(ls -d "$STAGE"/*.app | wc -l | tr -d ' '))"
echo "  подпись: ${ID:-ad-hoc}; нотаризация: $NOTARIZED"
