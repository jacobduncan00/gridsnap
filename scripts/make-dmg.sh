#!/usr/bin/env bash
# Builds build/GridSnap.dmg: the classic "drag the app onto Applications" installer window.
#   Usage: scripts/make-dmg.sh [--no-build]
#   --no-build   reuse the existing build/GridSnap.app instead of rebuilding it
#
# Only uses tools that ship with macOS (hdiutil, osascript/Finder). The first run may show a prompt asking
# your terminal to control Finder; that is how the window layout (icon positions, background) gets applied.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/GridSnap.app"
DMG="$ROOT/build/GridSnap.dmg"
VOL="GridSnap"
STAGE="$ROOT/build/dmg-stage"
RW="$ROOT/build/GridSnap-rw.dmg"

# Window geometry (points). The icon slots must match scripts/make-dmg-background.swift.
WIN_W=660; WIN_H=400; WIN_X=200; WIN_Y=120
TITLEBAR=28                       # Finder's bounds include the title bar; the content area is WIN_H tall
APP_X=165; APP_Y=190; APPS_X=495; APPS_Y=190

[[ "${1:-}" == "--no-build" ]] || "$ROOT/scripts/build-app.sh"
[[ -d "$APP" ]] || { echo "error: $APP not found; run scripts/build-app.sh first" >&2; exit 1; }

# Unmount a stale copy from an earlier run, if any.
hdiutil detach "/Volumes/$VOL" -force >/dev/null 2>&1 || true

rm -rf "$STAGE" "$RW" "$DMG"
mkdir -p "$STAGE/.background"
cp -R "$APP" "$STAGE/GridSnap.app"
ln -s /Applications "$STAGE/Applications"
swift "$ROOT/scripts/make-dmg-background.swift" "$STAGE/.background/background.png"
cp "$APP/Contents/Resources/AppIcon.icns" "$STAGE/.VolumeIcon.icns"

# Writable image sized to the payload plus headroom, then fill it from the staging folder.
SIZE_MB=$(( $(du -sm "$STAGE" | cut -f1) + 20 ))
hdiutil create -srcfolder "$STAGE" -volname "$VOL" -fs HFS+ -format UDRW -size "${SIZE_MB}m" -ov "$RW" >/dev/null
DEVICE="$(hdiutil attach "$RW" -readwrite -noverify -noautoopen | awk '/Apple_HFS/ {print $1; exit}')"
trap 'hdiutil detach "$DEVICE" -force >/dev/null 2>&1 || true' EXIT

# Custom volume icon (SetFile ships with the Xcode command-line tools).
if command -v SetFile >/dev/null; then SetFile -a C "/Volumes/$VOL"; fi

# Let Finder apply the layout, which it persists to the volume's .DS_Store.
# (A failure here, e.g. no GUI session, only costs the pretty layout; the DMG still works.)
osascript <<OSA || echo "warning: Finder layout failed; building a plain DMG" >&2
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {$WIN_X, $WIN_Y, $((WIN_X + WIN_W)), $((WIN_Y + WIN_H + TITLEBAR))}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 128
    set text size of opts to 13
    set background picture of opts to file ".background:background.png"
    set position of item "GridSnap.app" of container window to {$APP_X, $APP_Y}
    set position of item "Applications" of container window to {$APPS_X, $APPS_Y}
    close
    open
    update without registering applications
    delay 2
    close
  end tell
end tell
OSA

sync
chflags hidden "/Volumes/$VOL/.background" "/Volumes/$VOL/.VolumeIcon.icns" 2>/dev/null || true
sleep 1
hdiutil detach "$DEVICE" >/dev/null
trap - EXIT

hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null
rm -rf "$RW" "$STAGE"
echo "Built $DMG ($(du -h "$DMG" | cut -f1))"
