#!/usr/bin/env bash
set -euo pipefail

CONFIG="${1:-debug}"
APP_NAME="Hipee"
EXEC_NAME="HipeePosture"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "▶︎ swift build ($CONFIG)…"
swift build -c "$CONFIG" --package-path "$ROOT"

BIN_DIR="$(swift build -c "$CONFIG" --package-path "$ROOT" --show-bin-path)"
BIN_PATH="$BIN_DIR/$EXEC_NAME"
APP="$ROOT/build/$APP_NAME.app"

echo "▶︎ assembling $APP…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_PATH" "$APP/Contents/MacOS/$EXEC_NAME"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"

echo "▶︎ ad-hoc codesign…"
codesign --force --deep --sign - "$APP"

echo "✅ Built $APP"
echo "   Run:  open \"$APP\""
