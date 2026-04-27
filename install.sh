#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$HOME/.local/tts"
PLIST_LABEL="local.kokoro-hotkey"
PLIST_PATH="$HOME/Library/LaunchAgents/$PLIST_LABEL.plist"
HS_DIR="$HOME/.hammerspoon"

red()   { printf '\033[31m%s\033[0m\n' "$1"; }
green() { printf '\033[32m%s\033[0m\n' "$1"; }
blue()  { printf '\033[34m%s\033[0m\n' "$1"; }

blue "==> Checking prerequisites"

if [[ "$(uname)" != "Darwin" ]]; then
  red "This installer only supports macOS."
  exit 1
fi

if ! command -v uv >/dev/null 2>&1; then
  red "uv is required. Install: brew install uv"
  exit 1
fi

if ! command -v brew >/dev/null 2>&1; then
  red "Homebrew is required. Install: https://brew.sh"
  exit 1
fi

if [[ ! -d "/Applications/Hammerspoon.app" ]]; then
  blue "==> Installing Hammerspoon"
  brew install --cask hammerspoon
fi

blue "==> Setting up server at $ROOT"
mkdir -p "$ROOT"
cp "$REPO_DIR/server.py"          "$ROOT/server.py"
cp "$REPO_DIR/pyproject.toml"     "$ROOT/pyproject.toml"
cp "$REPO_DIR/download_models.sh" "$ROOT/download_models.sh"
chmod +x "$ROOT/download_models.sh"

blue "==> Installing Python dependencies"
uv sync --project "$ROOT"

blue "==> Downloading Kokoro model files (about 340MB on first run)"
"$ROOT/download_models.sh"

blue "==> Installing LaunchAgent"
mkdir -p "$HOME/Library/LaunchAgents"
sed "s|__HOME__|$HOME|g" \
  "$REPO_DIR/launchd/$PLIST_LABEL.plist.template" \
  > "$PLIST_PATH"
launchctl unload "$PLIST_PATH" 2>/dev/null || true
launchctl load -w "$PLIST_PATH"

blue "==> Installing Hammerspoon module"
mkdir -p "$HS_DIR"
cp "$REPO_DIR/hammerspoon/tts.lua" "$HS_DIR/tts.lua"

INIT_LUA="$HS_DIR/init.lua"
touch "$INIT_LUA"
if ! grep -qE '^[[:space:]]*require[[:space:]]*\([[:space:]]*"tts"[[:space:]]*\)' "$INIT_LUA"; then
  printf '\n-- Kokoro TTS hotkey + menubar\nrequire("tts")\n' >> "$INIT_LUA"
fi

blue "==> Reloading Hammerspoon"
open -a Hammerspoon || true

green "Done."
cat <<EOF

Next steps:
  1. Grant Hammerspoon Accessibility permission:
       System Settings -> Privacy & Security -> Accessibility -> toggle Hammerspoon ON
     (without this, Cmd+I cannot read your selection)
  2. From the Hammerspoon menubar icon, click "Reload Config" once.
  3. Highlight any text and press Cmd+I.

Hotkeys:
  Cmd+I        speak selection
  Cmd+Shift+I  stop playback

Click the "TTS" menubar item to change voice or speed.
Server log: $ROOT/server.log
EOF
