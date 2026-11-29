#!/bin/bash
# Двойной щелчок в Finder — собрать и установить все инструменты и «Mom's Tool Toys».
# Открывается в Терминале, проверяет, что нужно для сборки, и запускает ./install.sh.
cd "$(dirname "$0")" || exit 1
. ./launcher/installation-language.sh

pause() {
  if [[ -t 0 ]]; then
    echo
    read -r -n 1 -s -p "$(installer_text pause)" || true
    echo
  fi
}

SELECTED_LANGUAGE=$(installer_saved_language)
installer_use_language "$SELECTED_LANGUAGE"
if [[ -t 0 ]]; then
  installer_choose_language "$SELECTED_LANGUAGE" || exit 1
  installer_use_language "$SELECTED_LANGUAGE"
fi

installer_message title
echo

if ! xcode-select -p >/dev/null 2>&1 || ! command -v swiftc >/dev/null 2>&1; then
  installer_message xcode_required
  installer_message xcode_steps
  xcode-select --install 2>/dev/null
  pause; exit 1
fi

# Node нужен только WifiMom; если запускать из Finder, nvm/Homebrew могут быть не в PATH.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
[ -s "$HOME/.nvm/nvm.sh" ] && . "$HOME/.nvm/nvm.sh" >/dev/null 2>&1
if ! command -v node >/dev/null 2>&1; then
  installer_message node_required
  installer_message node_steps
  pause; exit 1
fi

if ./install.sh --language "$SELECTED_LANGUAGE"; then
  echo
  installer_message launching
  open -a "Mom's Tool Toys" 2>/dev/null
else
  echo
  installer_message install_failed
  pause; exit 1
fi
pause
