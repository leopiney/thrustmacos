#!/bin/bash
# Full deploy: .dext + app + daemon, all signed with "DriverKit Dev".
# Run ONCE after building the dext. Requires:
#   sudo systemextensionsctl reset
#   reboot
#   sudo bash tools/deploy_signed.sh
set -e

SIGN_ID="DriverKit Dev"

# Paths
DEXTPATH="/Users/leo/Library/Developer/Xcode/DerivedData/WheelerGamepadDriver-bklpjyjzannkgufeuamypzkvgspc/Build/Products/Debug-driverkit/WheelerGamepadDriver.dext"
DEXT_ENT="/Users/leo/workspace/game-controller/WheelerHost-V1/DriverKit/WheelerGamepadDriver/WheelerGamepadDriver/WheelerGamepadDriver.entitlements"
APP_ENT="/Users/leo/workspace/game-controller/ThrustMacos/ThrustMacos/ThrustMacos.entitlements"
APP="/Applications/ThrustMacos.app"
SE_DIR="$APP/Contents/Library/SystemExtensions"
DEXT_BUNDLE="com.leopiney.ThrustMacos.WheelerGamepadDriver.dext"
DAEMON_DIR="$(cd "$(dirname "$0")/../WheelerHost-V1/DriverKit/WheelerGamepadDaemon" && pwd)"
DAEMON_ENT="$DAEMON_DIR/WheelerGamepadDaemon.entitlements"
LAUNCHD_PLIST="/Library/LaunchDaemons/com.wheeler.gamepad.daemon.plist"

echo "=== Killing ThrustMacos ==="
killall ThrustMacos 2>/dev/null || true

echo "=== Stopping daemon ==="
launchctl unload "$LAUNCHD_PLIST" 2>/dev/null || true
sleep 1

# --- .dext ---

echo "=== Replacing .dext in app ==="
rm -rf "$SE_DIR/$DEXT_BUNDLE"
mkdir -p "$SE_DIR"
cp -R "$DEXTPATH" "$SE_DIR/$DEXT_BUNDLE"

echo "=== Signing .dext binary ==="
codesign --remove-signature "$SE_DIR/$DEXT_BUNDLE/WheelerGamepadDriver"
codesign -s "$SIGN_ID" --entitlements "$DEXT_ENT" --force \
  "$SE_DIR/$DEXT_BUNDLE/WheelerGamepadDriver"

echo "=== Signing .dext bundle ==="
codesign --remove-signature "$SE_DIR/$DEXT_BUNDLE"
codesign -s "$SIGN_ID" --entitlements "$DEXT_ENT" --force \
  "$SE_DIR/$DEXT_BUNDLE"

# --- App ---

echo "=== Signing app ==="
codesign -f -s "$SIGN_ID" --entitlements "$APP_ENT" "$APP"
xattr -rd com.apple.quarantine "$APP"

# --- Daemon ---

echo "=== Rebuilding daemon ==="
cd "$DAEMON_DIR"
make clean && make

echo "=== Installing and signing daemon ==="
cp WheelerGamepadDaemon /usr/local/bin/
codesign --force --sign "$SIGN_ID" --entitlements "$DAEMON_ENT" /usr/local/bin/WheelerGamepadDaemon

echo "=== Installing launchd plist ==="
cp "$DAEMON_DIR/com.wheeler.gamepad.daemon.plist" "$LAUNCHD_PLIST" 2>/dev/null || true
chmod 644 "$LAUNCHD_PLIST"

# --- Verify ---

echo ""
echo "=== Verifying signatures ==="
echo "--- .dext binary:"
codesign -dvv "$SE_DIR/$DEXT_BUNDLE/WheelerGamepadDriver" 2>&1 | grep -E "Authority|Identifier|Flags"
echo "--- .dext bundle:"
codesign -dvv "$SE_DIR/$DEXT_BUNDLE" 2>&1 | grep -E "Authority|Identifier|Flags"
echo "--- app:"
codesign -dvv "$APP" 2>&1 | grep -E "Authority|Identifier|Flags"
echo "--- daemon:"
codesign -dvv /usr/local/bin/WheelerGamepadDaemon 2>&1 | grep -E "Authority|Identifier|Flags"

# --- Launch ---

echo ""
echo "=== Starting daemon ==="
launchctl load "$LAUNCHD_PLIST"

echo "=== Launching app ==="
open "$APP"

echo ""
echo "Done. Click 'Install Virtual Gamepad' in the app, then verify:"
echo "  ps aux | grep _driverkit | grep -i wheeler"
echo ""
echo "If no process, check logs:"
echo "  log show --last 2m --predicate 'process == \"kernelmanagerd\"' 2>&1 | grep -i wheeler"
