#!/bin/bash
echo "=== Recent WheelerGamepad logs ==="
log show --last 5m --predicate 'eventMessage CONTAINS "WheelerGamepad"' 2>&1 | tail -30

echo ""
echo "=== kernelmanagerd logs ==="
log show --last 5m --predicate 'process == "kernelmanagerd" AND eventMessage CONTAINS "Wheeler"' 2>&1 | tail -10

echo ""
echo "=== IOKit HID devices ==="
ioreg -r -c IOHIDDevice 2>/dev/null | grep -B2 "Product" | grep "Product" | sort -u
