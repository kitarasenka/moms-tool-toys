# Общая настройка языка для установщика и Mom's Tool Toys.app.
INSTALLER_LANGUAGE_FILE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/l10n"

installer_supports_language() {
  case "$1" in auto|ru|en|zh-Hans|de|fr|ar) return 0 ;; *) return 1 ;; esac
}

installer_saved_language() {
  local saved
  saved=$(defaults read local.momstooltoys LauncherLanguage 2>/dev/null) || saved=auto
  if installer_supports_language "$saved"; then printf '%s\n' "$saved"; else printf 'auto\n'; fi
}

installer_use_language() {
  INSTALLER_LANGUAGE=$1
  [[ "$INSTALLER_LANGUAGE" == auto ]] || return 0

  local preferred
  while IFS= read -r preferred; do
    preferred=${preferred//[[:space:]\",]/}
    case "$preferred" in
      zh-Hant*|zh-TW*|zh-HK*|zh-MO*) continue ;;
      zh|zh-Hans*|zh-CN*|zh-SG*) INSTALLER_LANGUAGE=zh-Hans; return ;;
      ar|ar-*|de|de-*|en|en-*|fr|fr-*|ru|ru-*)
        INSTALLER_LANGUAGE=${preferred%%-*}; return ;;
    esac
  done < <(defaults read -g AppleLanguages 2>/dev/null)
  INSTALLER_LANGUAGE=ru
}

installer_text() {
  local table="$INSTALLER_LANGUAGE_FILE_DIR/$INSTALLER_LANGUAGE.lproj/Installer.strings"
  plutil -extract "$1" raw -o - "$table"
}

installer_message() {
  local format
  format=$(installer_text "$1") || return
  shift
  printf "$format\n" "$@"
}

installer_choose_language() {
  local choice candidate default_option
  case "$1" in
    auto) default_option=0 ;; ru) default_option=1 ;; en) default_option=2 ;;
    zh-Hans) default_option=3 ;; de) default_option=4 ;; fr) default_option=5 ;; ar) default_option=6 ;;
  esac
  while true; do
    installer_message choose_language
    printf '%s\n' "0. $(installer_text automatic)" '1. Русский' '2. English' '3. 简体中文' \
      '4. Deutsch' '5. Français' '6. العربية'
    printf '%s [%s] ' "$(installer_text selection)" "$default_option"
    IFS= read -r choice || return 1
    case "$choice" in
      '') candidate=$1 ;;
      0) candidate=auto ;; 1) candidate=ru ;; 2) candidate=en ;; 3) candidate=zh-Hans ;;
      4) candidate=de ;; 5) candidate=fr ;; 6) candidate=ar ;;
      *) candidate=$choice ;;
    esac
    if installer_supports_language "$candidate"; then
      SELECTED_LANGUAGE=$candidate
      return
    fi
    installer_message invalid_choice
  done
}
