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

echo "=== Updating app binary ==="
cp "$DERIVED/Contents/MacOS/ThrustMacos" "$APP/Contents/MacOS/ThrustMacos"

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
