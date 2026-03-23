#!/bin/bash
# Stop the launchd-managed daemon and run a local build in the foreground.
# Useful for development — you see stderr output directly.
# Press Ctrl+C to stop.
#
# Usage: sudo bash tools/run_daemon_local.sh
set -e

LAUNCHD_PLIST="/Library/LaunchDaemons/com.wheeler.gamepad.daemon.plist"
DAEMON_DIR="$(cd "$(dirname "$0")/../WheelerHost-V1/DriverKit/WheelerGamepadDaemon" && pwd)"
SIGN_ID="DriverKit Dev"

echo "=== Stopping launchd daemon ==="
launchctl unload "$LAUNCHD_PLIST" 2>/dev/null || true

echo "=== Killing any existing daemon ==="
killall WheelerGamepadDaemon 2>/dev/null || true
sleep 1

echo "=== Building and signing daemon ==="
cd "$DAEMON_DIR"
make clean && make
codesign --force --sign "$SIGN_ID" --entitlements WheelerGamepadDaemon.entitlements ./WheelerGamepadDaemon

echo "=== Running daemon locally (Ctrl+C to stop) ==="
echo ""
./WheelerGamepadDaemon
