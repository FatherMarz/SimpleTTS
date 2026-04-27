#!/usr/bin/env bash
set -euo pipefail

ROOT="$HOME/.local/tts"
PLIST_LABEL="local.kokoro-hotkey"
PLIST_PATH="$HOME/Library/LaunchAgents/$PLIST_LABEL.plist"
HS_DIR="$HOME/.hammerspoon"

echo "==> Stopping LaunchAgent"
launchctl unload "$PLIST_PATH" 2>/dev/null || true
rm -f "$PLIST_PATH"

echo "==> Removing Hammerspoon module"
rm -f "$HS_DIR/tts.lua"
if [[ -f "$HS_DIR/init.lua" ]]; then
  # remove the require line and our marker comment
  sed -i '' -E '/^[[:space:]]*--[[:space:]]*Kokoro TTS hotkey \+ menubar[[:space:]]*$/d' "$HS_DIR/init.lua" || true
  sed -i '' -E '/^[[:space:]]*require[[:space:]]*\([[:space:]]*"tts"[[:space:]]*\)[[:space:]]*$/d' "$HS_DIR/init.lua" || true
fi

if [[ -d "$ROOT" ]]; then
  echo
  read -p "Remove $ROOT (includes ~340MB of Kokoro model files)? [y/N] " yn
  case "$yn" in
    [Yy]*) rm -rf "$ROOT"; echo "removed" ;;
    *) echo "kept (delete manually with: rm -rf $ROOT)" ;;
  esac
fi

echo
echo "Reload Hammerspoon (its menubar icon -> Reload Config) to finish."
