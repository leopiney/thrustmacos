#!/bin/bash
# Deploy updated ThrustMacos app + daemon WITHOUT touching the .dext or certs.
# Use this when only app code or daemon code changed (no driver changes).
#
# Usage: sudo bash tools/deploy_app.sh
set -e

SIGN_ID="DriverKit Dev"
APP="/Applications/ThrustMacos.app"
DERIVED="$HOME/Library/Developer/Xcode/DerivedData/ThrustMacos-amfeezqmqfxyngfwwuadadqysldy/Build/Products/Release/ThrustMacos.app"
DAEMON_DIR="$(cd "$(dirname "$0")/../WheelerHost-V1/DriverKit/WheelerGamepadDaemon" && pwd)"
DAEMON_ENT="$DAEMON_DIR/WheelerGamepadDaemon.entitlements"
LAUNCHD_PLIST="/Library/LaunchDaemons/com.wheeler.gamepad.daemon.plist"

echo "=== Stopping ThrustMacos app ==="
killall ThrustMacos 2>/dev/null || true

echo "=== Stopping daemon (releases dext connection) ==="
launchctl unload "$LAUNCHD_PLIST" 2>/dev/null || true
sleep 1

echo "=== Preserving .dext from installed app ==="
DEXT_BACKUP=$(mktemp -d)
if [ -d "$APP/Contents/Library/SystemExtensions" ]; then
    cp -R "$APP/Contents/Library/SystemExtensions" "$DEXT_BACKUP/"
fi

echo "=== Replacing app bundle ==="
rm -rf "$APP"
cp -R "$DERIVED" "$APP"

echo "=== Restoring .dext ==="
if [ -d "$DEXT_BACKUP/SystemExtensions" ]; then
    mkdir -p "$APP/Contents/Library"
    rm -rf "$APP/Contents/Library/SystemExtensions"
    cp -R "$DEXT_BACKUP/SystemExtensions" "$APP/Contents/Library/"
fi
rm -rf "$DEXT_BACKUP"

echo "=== Rebuilding daemon ==="
cd "$DAEMON_DIR"
make clean && make

echo "=== Installing and signing daemon ==="
cp WheelerGamepadDaemon /usr/local/bin/
codesign --force --sign "$SIGN_ID" --entitlements "$DAEMON_ENT" /usr/local/bin/WheelerGamepadDaemon

echo "=== Starting daemon ==="
launchctl load "$LAUNCHD_PLIST"

echo "=== Launching app ==="
open "$APP"

echo ""
echo "Done. App and daemon updated (dext untouched)."
