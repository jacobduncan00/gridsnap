#!/usr/bin/env bash
# Builds GridSnap.app (release) into ./build.   Usage: scripts/build-app.sh [--install]
#   --install   also copies the app to /Applications and relaunches it
# Run scripts/setup-signing.sh once first (or set SIGN_IDENTITY) so the Accessibility grant survives rebuilds.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/GridSnap.app"
BUNDLE_ID="dev.local.GridSnap"
# Signing: prefer an explicit SIGN_IDENTITY, then the local identity from scripts/setup-signing.sh
# (stable across rebuilds, so the Accessibility grant sticks), else ad-hoc (grant resets every build).
LOCAL_KC="$HOME/.gridsnap/signing.keychain-db"
KC_ARGS=()
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  if [[ -f "$LOCAL_KC" ]]; then
    security unlock-keychain -p "" "$LOCAL_KC"
    SIGN_IDENTITY="GridSnap Local Signing"; KC_ARGS=(--keychain "$LOCAL_KC")
  else
    SIGN_IDENTITY="-"
    echo "note: ad-hoc signing; run scripts/setup-signing.sh once so Accessibility access survives rebuilds" >&2
  fi
fi

cd "$ROOT"
# Version comes from the VERSION file (override with VERSION=x.y.z); the build number is the commit count.
VERSION="${VERSION:-$(tr -d '[:space:]' < "$ROOT/VERSION")}"
BUILD_NUMBER="${BUILD_NUMBER:-$(git -C "$ROOT" rev-list --count HEAD 2>/dev/null || echo 1)}"

# UNIVERSAL=1 builds for both Apple silicon and Intel (used for releases).
SWIFT_ARGS=(-c release)
[[ "${UNIVERSAL:-0}" == "1" ]] && SWIFT_ARGS+=(--arch arm64 --arch x86_64)
swift build "${SWIFT_ARGS[@]}"
BIN="$(swift build "${SWIFT_ARGS[@]}" --show-bin-path)/GridSnap"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/GridSnap"

# Icon
ICONSET="$ROOT/build/AppIcon.iconset"
rm -rf "$ICONSET"
swift "$ROOT/scripts/make-icon.swift" "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>GridSnap</string>
  <key>CFBundleDisplayName</key><string>GridSnap</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleExecutable</key><string>GridSnap</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
</dict>
</plist>
PLIST

codesign --force --deep ${KC_ARGS[@]+"${KC_ARGS[@]}"} --sign "$SIGN_IDENTITY" --identifier "$BUNDLE_ID" "$APP"
echo "Built $APP (version $VERSION, build $BUILD_NUMBER)"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x GridSnap 2>/dev/null || true
  rm -rf /Applications/GridSnap.app
  cp -R "$APP" /Applications/GridSnap.app
  open /Applications/GridSnap.app
  echo "Installed to /Applications/GridSnap.app"
fi
