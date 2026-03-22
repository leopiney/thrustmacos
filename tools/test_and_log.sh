#!/bin/bash
# Run the virtual gamepad test and capture system log
echo "Starting virtual gamepad test..."
sudo /Users/leo/workspace/game-controller/tools/virtual_gamepad_v2 &
PID=$!
sleep 3
kill $PID 2>/dev/null
wait $PID 2>/dev/null

echo ""
echo "=== System Log (last 10 seconds, HID/AMFI related) ==="
log show --last 10s --predicate 'eventMessage CONTAINS "HID" OR eventMessage CONTAINS "AMFI" OR eventMessage CONTAINS "UserDevice" OR eventMessage CONTAINS "hid.virtual"' 2>&1 | grep -v "==" | tail -40
