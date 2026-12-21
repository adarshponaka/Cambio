#!/bin/zsh
# Renders the App Store screenshots (1290x2796, the 6.9" iPhone size) into AppStore/screenshots/.
# Captions and scenarios are in StoreShot.all in CaboPreview/CaboPreviewApp.swift.
#
# Usage: scripts/store-shots.sh
# Env:   CABO_DERIVED  build folder (default: $TMPDIR/cabo-preview-build)
set -euo pipefail

DEVICE="iPhone 14 Pro Max"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED="${CABO_DERIVED:-${TMPDIR:-/tmp}/cabo-preview-build}"
OUT="$ROOT/AppStore/screenshots"
BUNDLE=com.adarshponaka.CaboPreview

UDID=$(xcrun simctl list devices available | grep -F "    $DEVICE (" | head -1 | grep -oE '[0-9A-F]{8}-[0-9A-F-]{27}' | head -1 || true)
if [[ -z "$UDID" ]]; then
  echo "No available simulator named \"$DEVICE\"."
  exit 1
fi

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null

echo "Building Cambio Preview…"
xcodebuild -project "$ROOT/Cabo.xcodeproj" -scheme CaboPreview -destination "id=$UDID" \
  -derivedDataPath "$DERIVED" build -quiet

xcrun simctl install "$UDID" "$DERIVED/Build/Products/Debug-iphonesimulator/CaboPreview.app"
xcrun simctl launch --console-pty --terminate-running-process "$UDID" "$BUNDLE" -storeShots YES \
  | grep -v "^$BUNDLE:" || true

DATA=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)
rm -rf "$OUT" && mkdir -p "$OUT"
cp "$DATA"/Documents/store/*.png "$OUT/"
for f in "$OUT"/*.png; do
  echo "$(basename "$f"): $(sips -g pixelWidth -g pixelHeight "$f" | awk '/pixel/ {printf "%s ", $2}')"
done
echo "Screenshots: $OUT"
