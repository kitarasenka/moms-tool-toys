#!/bin/bash
# Ставит всё разом: все инструменты и общий запуск «Mom's Tool Toys» — в /Applications
# (или ~/Applications, если нет прав). Каждый инструмент можно ставить и отдельно своим скриптом.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
. "$ROOT/launcher/installation-language.sh"

language=$(installer_saved_language)
requested_language=
show_help=false
installer_use_language "$language"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --language)
      if [[ $# -lt 2 ]] || ! installer_supports_language "$2"; then
        installer_message invalid_arguments "${2:---language}" >&2
        installer_message usage >&2
        exit 2
      fi
      requested_language=$2
      installer_use_language "$requested_language"
      shift 2 ;;
    -h|--help) show_help=true; shift ;;
    *)
      installer_message invalid_arguments "$1" >&2
      installer_message usage >&2
      exit 2 ;;
  esac
done
if "$show_help"; then installer_message usage; exit 0; fi

DEST=/Applications
[ -w "$DEST" ] || DEST="$HOME/Applications"
mkdir -p "$DEST"

# Штатные скрипты сборки сохраняют свой подробный вывод для диагностики ошибок.
log=$(mktemp)
trap 'rm -f "$log"' EXIT
run_step() {
  local status
  if "$@" >"$log" 2>&1; then return 0; else status=$?; fi
  cat "$log" >&2
  return "$status"
}

installer_message installing WifiMom
run_step "$ROOT/wifimom/app/install.sh"
installer_message installed "$DEST/WifiMom.app"

# Собранное приложение из <папка>/build → $DEST (закрыв запущенную копию).
install_built() {  # <путь к .app> <bundle id> [старое имя .app]
  local src="$1" id="$2" name; name="$(basename "$1")"
  if pgrep -fq "$DEST/$name/Contents/MacOS/"; then
    osascript -e "quit app id \"$id\"" || true; sleep 1
  fi
  rm -rf "$DEST/$name" ${3:+"$DEST/$3"}
  cp -R "$src" "$DEST/$name"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST/$name" >/dev/null 2>&1 || true
  installer_message installed "$DEST/$name"
}

installer_message installing PerfMom
run_step "$ROOT/perfmom/Scripts/build_app.sh"
# До переименования приложение называлось PerfMon (bundle id остался прежним).
pgrep -xq PerfMon && { osascript -e 'quit app id "local.perfmon.app"' || true; sleep 1; }
install_built "$ROOT/perfmom/build/PerfMom.app" local.perfmon.app PerfMon.app

# SwiftPM-инструменты: папка, имя приложения, bundle id
for spec in "cleanermom CleanerMom local.cleanermom" "diskmom DiskMom local.diskmom" \
            "privacymom PrivacyMom local.privacymom" "batterymom BatteryMom local.batterymom" \
            "clipmom ClipMom local.clipmom" "helpmom HelpMom local.helpmom" \
            "safetymom SafetyMom local.safetymom" "keymom KeyMom local.keymom" \
            "desktopmom DesktopMom local.desktopmom" "timemom TimeMom local.timemom"; do
  set -- $spec
  installer_message installing "$2"
  run_step "$ROOT/$1/Scripts/build_app.sh"
  install_built "$ROOT/$1/build/$2.app" "$3"
done

installer_message installing "Mom's Tool Toys"
run_step "$ROOT/launcher/install.sh"
installer_message installed "$DEST/Mom's Tool Toys.app"

if [[ -n "$requested_language" ]]; then
  defaults write local.momstooltoys LauncherLanguage -string "$requested_language"
fi

echo
installer_message complete
