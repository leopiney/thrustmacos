#!/bin/bash
# Build both the DriverKit extension and the ThrustMacos app.
# Run this before deploy_signed.sh (full deploy) or deploy_app.sh (app-only deploy).
#
# Usage: bash tools/build_all.sh
set -e

echo "=== Building DriverKit extension (dext) ==="
cd /Users/leo/workspace/game-controller/WheelerHost-V1/DriverKit/WheelerGamepadDriver
xcodebuild -project WheelerGamepadDriver.xcodeproj -scheme WheelerGamepadDriver -configuration Debug \
  CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO

echo ""
echo "=== Building ThrustMacos app ==="
cd /Users/leo/workspace/game-controller/ThrustMacos
xcodebuild -project ThrustMacos.xcodeproj -scheme ThrustMacos -configuration Release

echo ""
echo "Done. Both builds complete."
echo "Next steps:"
echo "  - App-only changes:  sudo bash tools/deploy_app.sh"
echo "  - Full deploy (dext): sudo systemextensionsctl reset && reboot, then sudo bash tools/deploy_signed.sh"
