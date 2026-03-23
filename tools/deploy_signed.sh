#!/bin/bash
set -e

DEXTPATH="/Users/leo/workspace/game-controller/WheelerHost-V1/DriverKit/WheelerGamepadDriver/build/Debug-driverkit/WheelerGamepadDriver.dext"
DEXT_ENT="/Users/leo/workspace/game-controller/WheelerHost-V1/DriverKit/WheelerGamepadDriver/WheelerGamepadDriver/WheelerGamepadDriver.entitlements"
APP_ENT="/Users/leo/workspace/game-controller/ThrustMacos/ThrustMacos/ThrustMacos.entitlements"
APP="/Applications/ThrustMacos.app"
SE_DIR="$APP/Contents/Library/SystemExtensions"
DEXT_BUNDLE="com.leopiney.ThrustMacos.WheelerGamepadDriver.dext"

echo "=== Killing ThrustMacos ==="
killall ThrustMacos 2>/dev/null || true

echo "=== Replacing .dext in app ==="
sudo rm -rf "$SE_DIR/$DEXT_BUNDLE"
sudo mkdir -p "$SE_DIR"
sudo cp -R "$DEXTPATH" "$SE_DIR/$DEXT_BUNDLE"

echo "=== Stripping linker signature from .dext binary ==="
sudo codesign --remove-signature "$SE_DIR/$DEXT_BUNDLE/WheelerGamepadDriver"

echo "=== Signing .dext binary (inner) ==="
sudo codesign -s "DriverKit Dev" --entitlements "$DEXT_ENT" --force \
  "$SE_DIR/$DEXT_BUNDLE/WheelerGamepadDriver"

echo "=== Stripping linker signature from .dext bundle ==="
sudo codesign --remove-signature "$SE_DIR/$DEXT_BUNDLE"

echo "=== Signing .dext bundle (inner) ==="
sudo codesign -s "DriverKit Dev" --entitlements "$DEXT_ENT" --force \
  "$SE_DIR/$DEXT_BUNDLE"

echo "=== Signing app (outer, no --deep) ==="
sudo codesign -f -s "DriverKit Dev" --entitlements "$APP_ENT" "$APP"

echo "=== Removing quarantine ==="
sudo xattr -rd com.apple.quarantine "$APP"

echo ""
echo "=== Verifying signatures ==="
echo "--- .dext binary:"
codesign -dvv "$SE_DIR/$DEXT_BUNDLE/WheelerGamepadDriver" 2>&1 | grep -E "Authority|Identifier|Flags"
echo "--- .dext bundle:"
codesign -dvv "$SE_DIR/$DEXT_BUNDLE" 2>&1 | grep -E "Authority|Identifier|Flags"
echo "--- app:"
codesign -dvv "$APP" 2>&1 | grep -E "Authority|Identifier|Flags"

echo ""
echo "=== Launching app ==="
open /Applications/ThrustMacos.app
echo ""
echo "Click 'Install Virtual Gamepad' in the app, then wait 10 seconds and run:"
echo "  ps aux | grep _driverkit | grep -i wheeler"
echo ""
echo "If no process, check logs:"
echo "  log show --last 2m --predicate 'process == \"kernelmanagerd\"' 2>&1 | grep -i wheeler"
