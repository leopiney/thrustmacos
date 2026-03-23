#!/bin/bash
echo "=== kernelmanagerd logs about our driver ==="
log show --last 10m --predicate 'process == "kernelmanagerd"' 2>&1 | grep -i "wheeler\|leopiney\|gamepad\|match\|load\|start\|error\|fail" | tail -20

echo ""
echo "=== sysextd state changes ==="
log show --last 10m --predicate 'process == "sysextd"' 2>&1 | grep -i "wheeler.*state\|wheeler.*start\|wheeler.*enabling\|wheeler.*enabled\|wheeler.*error" | tail -10
