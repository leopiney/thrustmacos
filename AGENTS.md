# AGENTS.md — Context for AI Agents

This file explains the project for AI agents (Claude Code, etc.) working in this codebase. Read this before making changes.

---

## What this project is

A macOS DriverKit system extension that presents a virtual Xbox gamepad to the OS, fed live by a Thrustmaster T-Flight Stick X flight stick. The goal is to make GeForce NOW (cloud gaming) see the flight stick as a standard gamepad.

Full pipeline:

```
T-Flight Stick X (USB HID)
  → ThrustMacos.app (Swift — IOKit HID reader + mapper)
    → UDP :12000
      → WheelerGamepadDaemon (C++ — forwards to driver)
        → WheelerGamepadDriver.dext (DriverKit — virtual HID device)
          → macOS Game Controller framework
            → GeForce NOW / games
```

---

## Key architectural decisions (don't change without understanding why)

### All mapping logic is in the Swift app

`InputMapper.swift` builds the final 9-byte `XboxHIDReport` struct. The daemon and driver are intentionally dumb byte-forwarders. This was a deliberate pivot: putting logic in the dext meant every mapping tweak required rebuilding the extension, reinstalling it (with `systemextensionsctl reset`), and rebooting. That loop takes 5–10 minutes. A Swift app rebuild takes seconds.

**Do not move mapping logic into the daemon or driver unless you have a compelling reason and the user explicitly agrees.**

### Two-class DriverKit architecture

The dext has three classes:
- `WheelerGamepadService` — root `IOService`, matches on `IOUserResources`
- `WheelerGamepadDriver` — `IOUserHIDDevice`, the actual virtual controller
- `WheelerGamepadUserClient` — `IOUserClient`, receives 9-byte reports from the daemon

A single-class design (one class doing everything) does not work with macOS's DriverKit HID family. This was discovered by reading Karabiner-Elements source. Do not collapse these into one class.

### The report struct must be `__attribute__((packed))`

`WheelerGamepadTypes.h` defines `WheelerHIDReport` as a packed struct. The daemon serializes it on one side; the driver deserializes on the other. Any padding mismatch silently corrupts all input. The struct is exactly 9 bytes. If you add fields, update both sides and verify with `sizeof()`.

### arm64e, not arm64

DriverKit extensions on Apple Silicon must be compiled as `arm64e`. The kernel enforces this before signing or AMFI checks. `ARCHS = arm64e` must be set in `WheelerGamepadDriver.xcodeproj/project.pbxproj`. If you see `exec_mach_imgact: disallowing arm64 platform driverkit binary`, this setting was lost.

### SIP and AMFI must be disabled

There is no Apple Developer Program membership. The dext is signed with a self-signed "DriverKit Dev" certificate. macOS normally rejects this. The workarounds are:
- `csrutil disable` (in Recovery Mode)
- `sudo nvram boot-args="amfi_get_out_of_my_way=1"` + reboot

Do not suggest "just sign it properly" without acknowledging this requires purchasing the Developer Program.

---

## File map — what to edit for common tasks

| Task | File(s) |
|------|---------|
| Change axis/button mapping | `ThrustMacos/ThrustMacos/Mapping/InputMapper.swift` |
| Add a new mapping preset | `InputMapper.swift` — add to `Preset` enum and `applyPreset()` |
| Change HID device descriptor | `WheelerHost-V1/DriverKit/GamepadModule/WheelerGamepadDriver.cpp` — `newReportDescriptor()` |
| Change report struct layout | `WheelerGamepadTypes.h` + `InputMapper.swift` `XboxHIDReport` (must stay in sync) |
| Fix UI issues | `ThrustMacos/ThrustMacos/ContentView.swift` |
| Fix daemon startup / IOKit connection | `WheelerHost-V1/DriverKit/WheelerGamepadDaemon/WheelerGamepadDaemon.cpp` |
| Change how the system extension is installed | `ThrustMacos/ThrustMacos/DriverKit/SystemExtensionInstaller.swift` |
| Change build/deploy process | `tools/build_all.sh`, `tools/deploy_signed.sh`, `tools/deploy_app.sh` |

---

## Build and deploy

### Build both targets

```bash
bash tools/build_all.sh
```

### Deploy — app only (fast path, no dext changes)

```bash
bash tools/build_all.sh
sudo bash tools/deploy_app.sh
```

Use this when only Swift code changed. No reboot needed.

### Deploy — full (dext changed)

```bash
# One-time reset (clears cached extension)
sudo systemextensionsctl reset
# reboot
sudo bash tools/deploy_signed.sh
```

This signs and installs the dext, app, and daemon. Prompts the user to approve the extension in System Settings.

### Build daemon only

```bash
cd WheelerHost-V1/DriverKit/WheelerGamepadDaemon
make
```

---

## Testing changes

### Swift app changes (mapping, UI)

1. `bash tools/build_all.sh && sudo bash tools/deploy_app.sh`
2. Open ThrustMacos.app — live input display shows axis values and button states immediately
3. Open a browser gamepad tester to verify the virtual controller receives correct input

### DriverKit changes

Full deploy cycle required (see above). Verify with:
```bash
ps aux | grep _driverkit | grep -i wheeler   # dext process
log show --last 2m --predicate 'process == "kernelmanagerd"' 2>&1 | grep -i wheeler
```

### Daemon changes

```bash
cd WheelerHost-V1/DriverKit/WheelerGamepadDaemon
make && sudo make install && sudo make stop && sudo make start
tail -f /var/log/wheeler-gamepad-daemon.log
```

---

## Entitlements — don't remove any

The entitlements are the minimal set that actually works. Missing one caused a real debugging session.

**WheelerGamepadDriver.entitlements:**
- `com.apple.developer.driverkit` — required for any dext
- `com.apple.developer.driverkit.allow-third-party-userclients` — allows the daemon to connect
- `com.apple.developer.driverkit.family.hid.device` — allows `IOUserHIDDevice`
- `com.apple.developer.driverkit.transport.hid` — HID transport

**WheelerGamepadDaemon.entitlements:**
- `com.apple.developer.driverkit.communicates-with-drivers` — allows IOKit connection to dext
- `com.apple.developer.driverkit.userclient-access` — must list the exact dext bundle ID

**ThrustMacos.entitlements:**
- `com.apple.developer.system-extension.install` — allows activating the dext

---

## T-Flight HID specifics

The T-Flight Stick X uses vendor ID `0x044F`, product IDs: `0xB107`, `0xB108`, `0xB67B`, `0xB68C`.

Axis mapping (IOKit usage page 0x01 — Generic Desktop):
- `0x30` (X) — joystick X (left/right)
- `0x31` (Y) — joystick Y (forward/back)
- `0x32` (Z) — twist (rudder)
- `0x35` (Rz) — throttle (not twist — this was a bug, fixed in commit 8db9819)
- `0x33` (Rx) — brakes
- `0x34` (Ry) — accelerator
- `0x39` (Hat) — hat switch / D-pad

Buttons: 16 bits in a single `kHIDUsage_Button_1` to `kHIDUsage_Button_16` range.

---

## Logs and diagnostics

```bash
# Daemon output
tail -f /var/log/wheeler-gamepad-daemon.log

# System extension / kernelmanagerd
log show --last 2m --predicate 'process == "kernelmanagerd"' 2>&1 | grep -i wheeler

# AMFI / signing rejections
log show --last 2m --predicate 'process == "syspolicyd"' 2>&1 | grep -i wheeler

# Active dext process (only visible when dext is loaded)
ps aux | grep _driverkit | grep -i wheeler

# Daemon launchd status
sudo launchctl list | grep com.wheeler.gamepad.daemon
```
