#!/bin/zsh
# Renders the app icon with Cambio Preview and writes every size the asset catalogs need:
# the iMessage icon set (square and 4:3 sizes) and the container app's 1024px icon.
#
# Usage: scripts/make-icons.sh ["iPhone 14 Pro"]
set -euo pipefail

DEVICE="${1:-iPhone 14 Pro}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED="${CABO_DERIVED:-${TMPDIR:-/tmp}/cabo-preview-build}"
BUNDLE=com.adarshponaka.CaboPreview
MSG="$ROOT/Cabo MessagesExtension/Assets.xcassets/iMessage App Icon.stickersiconset"
APP="$ROOT/Cabo/Assets.xcassets/AppIcon.appiconset"

UDID=$(xcrun simctl list devices available | grep -F "    $DEVICE (" | head -1 | grep -oE '[0-9A-F]{8}-[0-9A-F-]{27}' | head -1 || true)
[[ -n "$UDID" ]] || { echo "No available simulator named \"$DEVICE\""; exit 1; }
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null

xcodebuild -project "$ROOT/Cabo.xcodeproj" -scheme CaboPreview -destination "id=$UDID" -derivedDataPath "$DERIVED" build -quiet
xcrun simctl install "$UDID" "$DERIVED/Build/Products/Debug-iphonesimulator/CaboPreview.app"
xcrun simctl launch --console-pty --terminate-running-process "$UDID" "$BUNDLE" -renderIcons YES | grep -E "^Icons" || true
SRC="$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)/Documents/icons"

square() { sips -z "$2" "$2" "$SRC/icon-square.png" --out "$1/$3" >/dev/null; }
wide() { sips -z "$3" "$2" "$SRC/icon-wide.png" --out "$1/$4" >/dev/null; }   # width $2, height $3

square "$MSG" 58 icon-29@2x.png
square "$MSG" 87 icon-29@3x.png
square "$MSG" 1024 icon-1024.png
wide "$MSG" 120 90 icon-60x45@2x.png
wide "$MSG" 180 135 icon-60x45@3x.png
wide "$MSG" 134 100 icon-67x50@2x.png
wide "$MSG" 148 110 icon-74x55@2x.png
wide "$MSG" 54 40 icon-27x20@2x.png
wide "$MSG" 81 60 icon-27x20@3x.png
wide "$MSG" 64 48 icon-32x24@2x.png
wide "$MSG" 96 72 icon-32x24@3x.png
wide "$MSG" 1024 768 icon-1024x768.png
square "$APP" 1024 icon-1024.png

cat > "$MSG/Contents.json" <<'JSON'
{
  "images" : [
    { "filename" : "icon-29@2x.png", "idiom" : "iphone", "scale" : "2x", "size" : "29x29" },
    { "filename" : "icon-29@3x.png", "idiom" : "iphone", "scale" : "3x", "size" : "29x29" },
    { "filename" : "icon-60x45@2x.png", "idiom" : "iphone", "scale" : "2x", "size" : "60x45" },
    { "filename" : "icon-60x45@3x.png", "idiom" : "iphone", "scale" : "3x", "size" : "60x45" },
    { "filename" : "icon-29@2x.png", "idiom" : "ipad", "scale" : "2x", "size" : "29x29" },
    { "filename" : "icon-67x50@2x.png", "idiom" : "ipad", "scale" : "2x", "size" : "67x50" },
    { "filename" : "icon-74x55@2x.png", "idiom" : "ipad", "scale" : "2x", "size" : "74x55" },
    { "filename" : "icon-1024.png", "idiom" : "ios-marketing", "scale" : "1x", "size" : "1024x1024" },
    { "filename" : "icon-27x20@2x.png", "idiom" : "universal", "platform" : "ios", "scale" : "2x", "size" : "27x20" },
    { "filename" : "icon-27x20@3x.png", "idiom" : "universal", "platform" : "ios", "scale" : "3x", "size" : "27x20" },
    { "filename" : "icon-32x24@2x.png", "idiom" : "universal", "platform" : "ios", "scale" : "2x", "size" : "32x24" },
    { "filename" : "icon-32x24@3x.png", "idiom" : "universal", "platform" : "ios", "scale" : "3x", "size" : "32x24" },
    { "filename" : "icon-1024x768.png", "idiom" : "ios-marketing", "platform" : "ios", "scale" : "1x", "size" : "1024x768" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON

cat > "$APP/Contents.json" <<'JSON'
{
  "images" : [
    { "filename" : "icon-1024.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON

echo "Icons written to the asset catalogs."
