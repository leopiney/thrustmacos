---
name: 2026-03-23 Xbox Controller Mapping + Deploy Scripts
description: Remapped T-Flight buttons/twist for Xbox-style gaming; fixed daemon signing and deploy scripts
type: project
---

## Input Mapping Overhaul (2026-03-23)

Remapped T-Flight HOTAS inputs to better simulate an Xbox controller for cloud gaming.

---

## Mapping Changes

### Twist Axis → L2/R2 Triggers
Previously mapped to Right Stick X. Now:
- Center (default) = no trigger input
- Twist positive (toward raw 255) = L2 (left trigger / brake)
- Twist negative (toward raw 0) = R2 (right trigger / throttle)

### Button Remapping

| T-Flight Button | Old Mapping | New Mapping |
|---|---|---|
| 1 | A | L1 (Left Bumper) |
| 2 | B | R1 (Right Bumper) |
| 3 | X | D-pad Down |
| 4 | Y | D-pad Up |
| 5 | Left Bumper | D-pad Left |
| 6 | Right Bumper | D-pad Right |
| 7-12 | Unchanged | Unchanged |

### Throttle Lever
No longer writes to `output.throttle` (since twist owns L2/R2 now). Still maps to Right Stick Y.

---

## Daemon D-pad Fix

The daemon (`WheelerGamepadDaemon.cpp`) previously set `dpad = 0` always, ignoring D-pad bits in the button bitmask. Now properly extracts D-pad bits (0x0400–0x2000) from the buttons field and converts to hat switch values (0–8). Strips D-pad bits from button field before passing to driver.

---

## Daemon Signing Fix

**Problem**: Daemon failed to connect to dext with `IOServiceOpen failed: 0xe00002e2` (`kIOReturnExclusiveAccess`).

**Root cause**: The daemon binary at `/usr/local/bin/WheelerGamepadDaemon` was only linker-signed (adhoc) — missing the required `com.apple.developer.driverkit.communicates-with-drivers` and `com.apple.developer.driverkit.userclient-access` entitlements.

**Fix**: Sign daemon with `"DriverKit Dev"` certificate + entitlements file. Updated Makefile `install` target to include signing step.

---

## Deploy Scripts

### `tools/deploy_app.sh` (NEW)
For routine updates when only app code or daemon code changed (no dext changes):
1. Stops app and daemon (releases dext connection)
2. Copies new app binary from Xcode DerivedData
3. Rebuilds, installs, and signs daemon
4. Restarts daemon via launchd
5. Launches app

Usage: `sudo bash tools/deploy_app.sh`

### `tools/deploy_signed.sh` (UPDATED)
Full deploy including dext, app, and daemon. Now also builds/signs the daemon.
Requires `sudo systemextensionsctl reset` + reboot before running.

Usage: `sudo bash tools/deploy_signed.sh`

---

## Files Changed
- `ThrustMacos/ThrustMacos/Mapping/InputMapper.swift` — button + twist remapping
- `WheelerHost-V1/DriverKit/WheelerGamepadDaemon/WheelerGamepadDaemon.cpp` — D-pad extraction from buttons
- `WheelerHost-V1/DriverKit/WheelerGamepadDaemon/Makefile` — sign daemon on install
- `tools/deploy_app.sh` — new lightweight deploy script
- `tools/deploy_signed.sh` — updated to include daemon
