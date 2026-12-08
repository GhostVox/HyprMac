#!/usr/bin/env bash
# Builds this fork's Release app for this Mac and installs it in
# /Applications, signed with the local self-signed "Ghostvox Local Code
# Signing" identity from the login keychain.
#
# The identity's certificate stays the same from build to build, so the
# app's designated requirement does too, and macOS keeps its Accessibility
# and Input Monitoring grants across rebuilds. (An ad-hoc signature pins the
# code hash, so every rebuild lost them.)
#
# Usage: scripts/build-personal.sh [--no-install]
set -euo pipefail

IDENTITY="Ghostvox Local Code Signing"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
DERIVED="$ROOT/build/personal"
APP="$DERIVED/Build/Products/Release/HyprMac.app"

if ! security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
    echo "error: signing identity \"$IDENTITY\" is not in the keychain" >&2
    exit 1
fi

cd "$ROOT"
xcodegen generate --quiet
xcodebuild -project HyprMac.xcodeproj -scheme HyprMac -configuration Release \
    -derivedDataPath "$DERIVED" -destination 'platform=macOS,arch=arm64' \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
    OTHER_CODE_SIGN_FLAGS="--timestamp=none" \
    build | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
# xcodegen rewrites the schemes in place; keep the committed ones
git checkout -q -- HyprMac.xcodeproj/xcshareddata

# re-sign inside out with the stable identity: Sparkle's helpers first,
# then the app with its own entitlements
sign() { codesign --force --timestamp=none --options runtime --sign "$IDENTITY" "$@"; }
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
if [ -d "$SPARKLE" ]; then
    for item in "$SPARKLE/XPCServices/"*.xpc "$SPARKLE/Updater.app" "$SPARKLE/Autoupdate"; do
        [ -e "$item" ] && sign "$item"
    done
    sign "$APP/Contents/Frameworks/Sparkle.framework"
fi
sign --entitlements HyprMac/HyprMac-Release.entitlements "$APP"
codesign --verify --deep --strict "$APP"
codesign -dr - "$APP" 2>&1 | tail -1

if [ "${1:-}" = "--no-install" ]; then
    echo "$APP"
    exit 0
fi

osascript -e 'quit app "HyprMac"' 2>/dev/null || true
sleep 2
pkill -x HyprMac 2>/dev/null || true
rm -rf /Applications/HyprMac.app
ditto "$APP" /Applications/HyprMac.app
open /Applications/HyprMac.app
echo "installed /Applications/HyprMac.app"
