#!/bin/zsh
# Records animations frame by frame: builds Cambio Preview, plays each scenario's last step on a simulator and
# saves a contact sheet of 16 frames per scenario to $CABO_SNAPSHOTS/filmstrips/.
#
# Usage: scripts/filmstrip.sh ["iPhone 14 Pro"] id1,id2,...|all [seconds between frames, default 0.04]
set -euo pipefail

DEVICE="${1:-iPhone 14 Pro}"
WHICH="${2:-all}"
INTERVAL="${3:-0.04}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED="${CABO_DERIVED:-${TMPDIR:-/tmp}/cabo-preview-build}"
OUT="${CABO_SNAPSHOTS:-${TMPDIR:-/tmp}/cabo-snapshots}/filmstrips"
BUNDLE=com.adarshponaka.CaboPreview

UDID=$(xcrun simctl list devices available | grep -F "    $DEVICE (" | head -1 | grep -oE '[0-9A-F]{8}-[0-9A-F-]{27}' | head -1 || true)
[[ -n "$UDID" ]] || { echo "No available simulator named \"$DEVICE\""; exit 1; }
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null

xcodebuild -project "$ROOT/Cabo.xcodeproj" -scheme CaboPreview -destination "id=$UDID" \
  -derivedDataPath "$DERIVED" build -quiet
xcrun simctl install "$UDID" "$DERIVED/Build/Products/Debug-iphonesimulator/CaboPreview.app"
xcrun simctl launch --console-pty --terminate-running-process "$UDID" "$BUNDLE" -filmstrip "$WHICH" -frameInterval "$INTERVAL" \
  | grep -E "^filmstrip|^Filmstrips" || true

DATA=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)
mkdir -p "$OUT"
for f in "$DATA"/Documents/snapshots/filmstrips/*.png; do
  sips -Z 1400 "$f" --out "$OUT/$(basename "$f")" >/dev/null
done
echo "Filmstrips: $OUT"
