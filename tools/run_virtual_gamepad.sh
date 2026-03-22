#!/bin/bash
# Sign and run the virtual gamepad test
TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
BINARY="$TOOLS_DIR/virtual_gamepad_v2"
ENTITLEMENTS="$TOOLS_DIR/virtual_hid.entitlements"

echo "Signing binary with entitlements..."
codesign -f -s - --entitlements "$ENTITLEMENTS" "$BINARY"
echo ""

echo "Running virtual gamepad (sudo required)..."
sudo "$BINARY"
