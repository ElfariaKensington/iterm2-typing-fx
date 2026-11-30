#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$ROOT_DIR/build/iTerm2TypingFX.app"
BIN_PATH="$APP_DIR/Contents/MacOS/iTerm2TypingFX"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$ROOT_DIR/Info.plist" "$APP_DIR/Contents/Info.plist"

swiftc -O \
  -framework Cocoa \
  -framework ApplicationServices \
  -framework QuartzCore \
  "$ROOT_DIR/Sources/ITermCursorTracker.swift" \
  "$ROOT_DIR/Sources/ParticleEngine.swift" \
  "$ROOT_DIR/Sources/OverlayWindow.swift" \
  "$ROOT_DIR/Sources/MenuBarController.swift" \
  "$ROOT_DIR/Sources/main.swift" \
  -o "$BIN_PATH"

SIGN_ID="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ && !/REVOKED/ {print $2; exit}')}"
if [ -n "$SIGN_ID" ]; then
  codesign --force --sign "$SIGN_ID" "$APP_DIR"
else
  codesign --force --sign - "$APP_DIR"
fi
echo "Built: $APP_DIR"
