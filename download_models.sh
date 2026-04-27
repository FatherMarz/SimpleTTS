#!/usr/bin/env bash
set -euo pipefail

DIR="$HOME/.local/tts/models"
mkdir -p "$DIR"
cd "$DIR"

ONNX_URL="https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/kokoro-v1.0.onnx"
VOICES_URL="https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/voices-v1.0.bin"

if [ ! -f "kokoro-v1.0.onnx" ]; then
  echo "Downloading kokoro-v1.0.onnx (~310MB)..."
  curl -L --fail -o kokoro-v1.0.onnx "$ONNX_URL"
fi

if [ ! -f "voices-v1.0.bin" ]; then
  echo "Downloading voices-v1.0.bin (~27MB)..."
  curl -L --fail -o voices-v1.0.bin "$VOICES_URL"
fi

echo "Done. Models in: $DIR"
ls -lh "$DIR"
