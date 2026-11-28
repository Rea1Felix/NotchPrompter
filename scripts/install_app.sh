#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DERIVED_DATA="$REPO_ROOT/.derivedData"
DEST_APP="/Applications/NotchPrompter.app"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

echo "==> Building Release NotchPrompter.app..."
xcodebuild \
  -project "$REPO_ROOT/NotchPrompter.xcodeproj" \
  -scheme NotchPrompter \
  -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$DERIVED_DATA" \
  build >/dev/null

SRC_APP="$DERIVED_DATA/Build/Products/Release/NotchPrompter.app"
[[ -d "$SRC_APP" ]] || { echo "ERROR: Built app not found at $SRC_APP" >&2; exit 1; }

echo "==> Installing to $DEST_APP..."
pkill -x NotchPrompter 2>/dev/null || true
sleep 0.5

rm -rf "$DEST_APP"
ditto "$SRC_APP" "$DEST_APP"
codesign --force --deep --sign - "$DEST_APP" >/dev/null 2>&1 || true

# Unregister old derivedData bundle so LaunchServices resolves /Applications/NotchPrompter.app cleanly
"$LSREGISTER" -u "$SRC_APP" >/dev/null 2>&1 || true
"$LSREGISTER" -u "$DERIVED_DATA/Build/Products/Debug/NotchPrompter.app" >/dev/null 2>&1 || true
"$LSREGISTER" -f -R -trusted "$DEST_APP" >/dev/null 2>&1 || true
touch "$DEST_APP"

echo "==> Installed: $DEST_APP"
echo "    Launch with: open \"$DEST_APP\""
