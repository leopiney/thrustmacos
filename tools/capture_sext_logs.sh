#!/bin/bash
# Capture system extension logs while you click "Install Virtual Gamepad"
echo "Capturing logs for 15 seconds... Click 'Install Virtual Gamepad' NOW!"
echo ""
log stream --predicate 'subsystem CONTAINS "systemextension" OR subsystem CONTAINS "sext" OR process CONTAINS "sysextd" OR process CONTAINS "ThrustMacos" OR eventMessage CONTAINS "SystemExtension" OR eventMessage CONTAINS "extension" OR eventMessage CONTAINS "WheelerGamepad" OR eventMessage CONTAINS "com.leopiney"' --timeout 15 2>&1
