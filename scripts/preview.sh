#!/bin/zsh
# Builds Cambio Preview, runs scenarios on a simulator, prints which screens need scrolling,
# and copies downscaled screenshots to $CABO_SNAPSHOTS/<device>/.
#
# Usage: scripts/preview.sh ["iPhone 14 Pro"] [all | id1,id2,...] [text size, e.g. xxxLarge or accessibility2]
# Env:   CABO_SNAPSHOTS  where to put the screenshots (default: $TMPDIR/cabo-snapshots)
#        CABO_DERIVED    build folder (default: $TMPDIR/cabo-preview-build)
set -euo pipefail

DEVICE="${1:-iPhone 14 Pro}"
WHICH="${2:-all}"
TEXT_SIZE="${3:-}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED="${CABO_DERIVED:-${TMPDIR:-/tmp}/cabo-preview-build}"
OUT="${CABO_SNAPSHOTS:-${TMPDIR:-/tmp}/cabo-snapshots}/${DEVICE// /-}${TEXT_SIZE:+-$TEXT_SIZE}"
EXTRA=()
[[ -n "$TEXT_SIZE" ]] && EXTRA+=(-dynamicType "$TEXT_SIZE")
BUNDLE=com.adarshponaka.CaboPreview

UDID=$(xcrun simctl list devices available | grep -F "    $DEVICE (" | head -1 | grep -oE '[0-9A-F]{8}-[0-9A-F-]{27}' | head -1 || true)
if [[ -z "$UDID" ]]; then
  echo "No available simulator named \"$DEVICE\". Options:"
  xcrun simctl list devices available | grep -E "iPhone"
  exit 1
fi

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null

echo "Building Cambio Preview…"
xcodebuild -project "$ROOT/Cabo.xcodeproj" -scheme CaboPreview -destination "id=$UDID" \
  -derivedDataPath "$DERIVED" build -quiet

xcrun simctl install "$UDID" "$DERIVED/Build/Products/Debug-iphonesimulator/CaboPreview.app"
xcrun simctl launch --console-pty --terminate-running-process "$UDID" "$BUNDLE" -snapshot "$WHICH" "${EXTRA[@]}" \
  | grep -v "^$BUNDLE:" || true

DATA=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)
SRC=$(ls -d "$DATA"/Documents/snapshots/*/ | head -1)
rm -rf "$OUT" && mkdir -p "$OUT"
for f in "$SRC"*.png; do
  sips -Z 1100 "$f" --out "$OUT/$(basename "$f")" >/dev/null
done
cp "$SRC/report.txt" "$OUT/"
echo "Screenshots: $OUT"
