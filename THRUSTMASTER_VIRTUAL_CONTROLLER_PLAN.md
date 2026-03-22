# Thrustmaster T-Flight to Virtual Game Controller Bridge for macOS

## Executive Summary

This document validates the feasibility of creating a virtual game controller on macOS that can receive input from a Thrustmaster T-Flight HOTAS and present it as a standard game controller recognizable by GeForce NOW.

**TL;DR: The idea is technically feasible and there's already an existing open-source solution! The WheelerHost-V1 project provides a complete DriverKit-based virtual gamepad system that we can adapt for your use case.**

## 🎉 MAJOR DISCOVERY: Existing Solution Found!

**[WheelerHost-V1](https://github.com/Fooderapp/WheelerHost-V1)** is a complete, production-ready DriverKit-based virtual gamepad system for macOS Sequoia. This changes everything about our approach!

### What WheelerHost Provides:
- ✅ Complete DriverKit system extension (`WheelerGamepadDriver.dext`)
- ✅ Full Xbox-style gamepad HID implementation
- ✅ Userspace daemon for UDP-to-HID bridge (`WheelerGamepadDaemon`)
- ✅ Python client library for easy integration
- ✅ Works with **free Apple Developer Account** (no organization required!)
- ✅ Sub-millisecond latency, 60+ Hz updates
- ✅ Flight simulator integration examples included

### Key Technical Details:
- **Signing**: Works with free Apple Developer account
- **macOS**: 10.15+ (optimized for Sequoia)
- **Protocol**: UDP on port 12000, 32-byte packets
- **Compatibility**: Universal Xbox controller compatibility

---

## Problem Statement

| Component | Status |
|-----------|--------|
| Thrustmaster T-Flight X | Detected in System Report (USB HID device) |
| macOS Game Controller Recognition | ❌ Not recognized in System Settings |
| GeForce NOW | Only supports standard gamepads (PS5, Xbox, Switch Pro) |
| Goal | Bridge HOTAS inputs → Virtual Game Controller → GeForce NOW |

### Why This Happens

1. **macOS Game Controller Framework**: Only recognizes devices that match specific HID profiles (MFi controllers, DualShock, DualSense, Xbox, Switch Pro)
2. **HOTAS Classification**: The T-Flight reports as a generic joystick/flight stick, not as a game controller
3. **GeForce NOW Limitation**: Cloud gaming services use the Game Controller framework, ignoring generic HID joysticks

---

## Research Findings

### Apple's GCVirtualController (❌ Won't Work)

Apple provides `GCVirtualController` in the Game Controller framework, but it's **application-scoped only**:

```swift
// This creates a virtual controller ONLY visible within your app
let config = GCVirtualController.Configuration()
config.elements = [GCInputLeftThumbstick, GCInputButtonA, GCInputButtonB]
let virtualController = GCVirtualController(configuration: config)
virtualController.connect()
```

**Why it won't work for GeForce NOW:**
- The virtual controller exists only within your application's process
- Other apps (like GeForce NOW) cannot see it
- It does not appear in System Settings → Game Controllers
- It's designed for on-screen touch controls, not system-level emulation

### What's Required: System-Level Virtual HID Device

For GeForce NOW to recognize the controller, we need to create a **virtual HID device at the system level** that:
1. Registers with the macOS HID subsystem
2. Reports itself with a game controller HID descriptor
3. Appears in System Settings → Game Controllers
4. Is visible to `gamecontrollerd` daemon

---

## Implementation Approaches

### Approach 1: DriverKit (Apple's Official Path) ⭐ Recommended

**What it is:** Apple's modern framework for creating system extensions (drivers) in user space.

**Architecture:**
```
┌─────────────────────────────────────────────────────────────────┐
│                        User Space                                │
│  ┌─────────────────┐    ┌─────────────────┐    ┌──────────────┐ │
│  │  HOTAS Reader   │───▶│  Input Mapper   │───▶│ DriverKit    │ │
│  │  (Swift App)    │    │  (Translation)  │    │ Client       │ │
│  └─────────────────┘    └─────────────────┘    └──────────────┘ │
│                                                       │          │
│  ┌────────────────────────────────────────────────────┼────────┐ │
│  │                  DriverKit Extension               ▼        │ │
│  │  ┌─────────────────────────────────────────────────────┐   │ │
│  │  │  VirtualGamepadDriver : IOUserHIDDevice             │   │ │
│  │  │  - HID Report Descriptor (Gamepad profile)          │   │ │
│  │  │  - Receives mapped inputs via IPC                   │   │ │
│  │  │  - Injects HID reports to system                    │   │ │
│  │  └─────────────────────────────────────────────────────┘   │ │
│  └─────────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                       Kernel Space                               │
│  ┌──────────────┐    ┌──────────────┐    ┌───────────────────┐  │
│  │ IOKit HID    │───▶│gamecontrollerd│───▶│ System Settings   │  │
│  │ Subsystem    │    │              │    │ Game Controllers  │  │
│  └──────────────┘    └──────────────┘    └───────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
                    ┌──────────────────┐
                    │   GeForce NOW    │
                    │   (Sees Gamepad) │
                    └──────────────────┘
```

**Required Entitlements:**
```xml
<key>com.apple.developer.driverkit</key>
<true/>
<key>com.apple.developer.driverkit.family.hid.device</key>
<true/>
<key>com.apple.developer.driverkit.family.hid.eventservice</key>
<true/>
<key>com.apple.developer.driverkit.transport.hid</key>
<true/>
<key>com.apple.developer.hid.virtual.device</key>
<true/>
```

**Pros:**
- Apple's officially supported approach
- Runs in user space (safer, easier to debug)
- Works on macOS 11+
- Future-proof

**Cons:**
- **Major Barrier**: Requires Apple Developer Program enrollment as an **Organization** (not Individual)
- Must apply to Apple for DriverKit entitlements (can take weeks/months)
- Requires proper code signing and notarization
- Complex development process

**Reference Implementation:** [Karabiner-DriverKit-VirtualHIDDevice](https://github.com/pqrs-org/Karabiner-DriverKit-VirtualHIDDevice)

---

### Approach 2: Fork/Extend Karabiner's Virtual HID Driver ⭐ Pragmatic

**What it is:** Leverage the existing Karabiner-DriverKit-VirtualHIDDevice project, which already has the entitlements and can create virtual HID devices.

**How it could work:**
1. Karabiner's driver currently supports virtual keyboard and mouse
2. Fork the project to add a virtual gamepad HID descriptor
3. Create a companion app that reads HOTAS input and sends to the driver

**Architecture:**
```
┌──────────────────────────────────────────────────────────────┐
│  Your App (Swift)                                            │
│  ┌─────────────────┐    ┌─────────────────┐                 │
│  │ IOKit HID       │───▶│ Input Mapper    │                 │
│  │ Client          │    │ HOTAS → Gamepad │                 │
│  │ (Read T-Flight) │    │                 │                 │
│  └─────────────────┘    └────────┬────────┘                 │
└──────────────────────────────────┼───────────────────────────┘
                                   │
                                   ▼ (Root process, IPC)
┌──────────────────────────────────────────────────────────────┐
│  Karabiner-DriverKit-VirtualHIDDevice (Modified)            │
│  + VirtualGamepad support                                    │
└──────────────────────────────────────────────────────────────┘
                                   │
                                   ▼
                         macOS HID Subsystem
                                   │
                                   ▼
                           GeForce NOW
```

**Pros:**
- Karabiner already has working DriverKit entitlements
- Open source, well-maintained
- Community support

**Cons:**
- Would need to contribute gamepad support upstream or maintain a fork
- Still requires the Karabiner system extension to be installed
- Karabiner's entitlements may only cover keyboard/mouse

---

### Approach 3: Legacy IOKit/foohid (⚠️ Not Recommended)

**What it is:** The old kernel extension approach for creating virtual HID devices.

**Why it's problematic:**
- Apple deprecated kernel extensions (kexts)
- Requires disabling System Integrity Protection (SIP) on modern macOS
- Security vulnerabilities (foohid is unsupported)
- May not work on macOS Ventura/Sonoma/Sequoia
- Won't survive macOS updates

**Verdict:** Avoid unless you're on an older macOS version and accept the risks.

---

### Approach 4: Hardware Solution (Alternative)

**What it is:** Use a microcontroller as a hardware bridge.

**Architecture:**
```
┌─────────────┐     USB      ┌─────────────────┐     USB      ┌─────────┐
│ Thrustmaster│─────────────▶│ Raspberry Pi    │─────────────▶│  Mac    │
│ T-Flight    │              │ Pico / Arduino  │              │         │
└─────────────┘              │ (USB Host +     │              └─────────┘
                             │  USB Device)    │
                             │                 │
                             │ Presents as     │
                             │ Xbox Controller │
                             └─────────────────┘
```

**Pros:**
- No macOS restrictions
- Works with any OS
- Physical device appears as genuine controller

**Cons:**
- Requires hardware purchase (~$15-30)
- More complex setup
- Additional latency
- Less elegant solution

---

## Recommended Implementation Plan

Given the constraints, here's a phased approach:

### Phase 1: Proof of Concept (1-2 weeks)

**Goal:** Validate that we can read HOTAS input and display it in a test UI.

```
Week 1-2 Tasks:
├── Day 1-2: Set up Swift/SwiftUI project
├── Day 3-4: Implement IOKit HID client to read T-Flight inputs
├── Day 5-7: Create UI showing real-time joystick/button states
├── Day 8-10: Implement input mapping logic (HOTAS → Gamepad schema)
└── Day 11-14: Test and refine mapping algorithms
```

**Deliverable:** macOS app that visualizes T-Flight input as a virtual gamepad.

**Technical Components:**

```swift
// Reading HOTAS via IOKit
import IOKit.hid

class HOTASReader {
    private var manager: IOHIDManager?

    func startReading() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))

        // Match Thrustmaster T-Flight (Vendor ID: 0x044F)
        let criteria: [String: Any] = [
            kIOHIDVendorIDKey: 0x044F,
            kIOHIDProductIDKey: 0xB108  // T-Flight Hotas X
        ]

        IOHIDManagerSetDeviceMatching(manager, criteria as CFDictionary)
        IOHIDManagerRegisterInputValueCallback(manager, inputCallback, nil)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }
}
```

### Phase 2: Input Mapping System (1 week)

**Goal:** Create a flexible mapping system to translate HOTAS inputs to gamepad inputs.

```swift
// Input mapping structure
struct InputMapping {
    // HOTAS inputs
    var throttleAxis: ClosedRange<Int> = -127...127
    var pitchAxis: ClosedRange<Int> = -127...127
    var rollAxis: ClosedRange<Int> = -127...127
    var yawAxis: ClosedRange<Int> = -127...127
    var buttons: [Int: GamepadButton] = [:]

    // Gamepad outputs
    enum GamepadButton {
        case a, b, x, y
        case leftBumper, rightBumper
        case leftTrigger, rightTrigger
        case leftStickClick, rightStickClick
        case start, select
        case dpadUp, dpadDown, dpadLeft, dpadRight
    }
}
```

### Phase 3: Virtual Controller Implementation (2-4 weeks)

**Option A: Apply for DriverKit Entitlements**
- Enroll as Organization in Apple Developer Program
- Apply for DriverKit entitlements
- Wait for approval (could be weeks)
- Implement DriverKit system extension

**Option B: Contribute to Karabiner Project**
- Fork Karabiner-DriverKit-VirtualHIDDevice
- Add virtual gamepad HID descriptor
- Implement IPC communication
- Test with GeForce NOW

**Option C: Hardware Bridge (Parallel Track)**
- Purchase Raspberry Pi Pico (~$4) or Arduino Pro Micro (~$10)
- Implement USB Host to read T-Flight
- Implement USB Device to present as Xbox controller
- Flash firmware and test

### Phase 4: Integration & Polish (1-2 weeks)

- Combine HOTAS reader with virtual controller output
- Create user-friendly configuration UI
- Add profile saving/loading
- Handle edge cases (device disconnect/reconnect)
- Test extensively with GeForce NOW

---

## HID Report Descriptor for Virtual Gamepad

For the virtual gamepad to be recognized, it needs a proper HID report descriptor:

```c
// Standard Gamepad HID Report Descriptor
static const uint8_t gamepadReportDescriptor[] = {
    0x05, 0x01,        // Usage Page (Generic Desktop)
    0x09, 0x05,        // Usage (Game Pad)
    0xA1, 0x01,        // Collection (Application)

    // Buttons (16 buttons)
    0x05, 0x09,        //   Usage Page (Button)
    0x19, 0x01,        //   Usage Minimum (Button 1)
    0x29, 0x10,        //   Usage Maximum (Button 16)
    0x15, 0x00,        //   Logical Minimum (0)
    0x25, 0x01,        //   Logical Maximum (1)
    0x95, 0x10,        //   Report Count (16)
    0x75, 0x01,        //   Report Size (1)
    0x81, 0x02,        //   Input (Data, Variable, Absolute)

    // Left Stick (X, Y)
    0x05, 0x01,        //   Usage Page (Generic Desktop)
    0x09, 0x30,        //   Usage (X)
    0x09, 0x31,        //   Usage (Y)
    0x15, 0x81,        //   Logical Minimum (-127)
    0x25, 0x7F,        //   Logical Maximum (127)
    0x75, 0x08,        //   Report Size (8)
    0x95, 0x02,        //   Report Count (2)
    0x81, 0x02,        //   Input (Data, Variable, Absolute)

    // Right Stick (Z, Rz)
    0x09, 0x32,        //   Usage (Z)
    0x09, 0x35,        //   Usage (Rz)
    0x15, 0x81,        //   Logical Minimum (-127)
    0x25, 0x7F,        //   Logical Maximum (127)
    0x75, 0x08,        //   Report Size (8)
    0x95, 0x02,        //   Report Count (2)
    0x81, 0x02,        //   Input (Data, Variable, Absolute)

    // Triggers (Rx, Ry)
    0x09, 0x33,        //   Usage (Rx) - Left Trigger
    0x09, 0x34,        //   Usage (Ry) - Right Trigger
    0x15, 0x00,        //   Logical Minimum (0)
    0x25, 0xFF,        //   Logical Maximum (255)
    0x75, 0x08,        //   Report Size (8)
    0x95, 0x02,        //   Report Count (2)
    0x81, 0x02,        //   Input (Data, Variable, Absolute)

    0xC0               // End Collection
};
```

---

## Project Structure

```
ThrustmasterBridge/
├── ThrustmasterBridge/              # Main App
│   ├── App/
│   │   ├── ThrustmasterBridgeApp.swift
│   │   └── AppDelegate.swift
│   ├── Views/
│   │   ├── MainView.swift
│   │   ├── ControllerVisualizerView.swift
│   │   ├── MappingConfigView.swift
│   │   └── SettingsView.swift
│   ├── Models/
│   │   ├── HOTASInput.swift
│   │   ├── GamepadOutput.swift
│   │   └── InputMapping.swift
│   ├── Services/
│   │   ├── HOTASReader.swift         # IOKit HID client
│   │   ├── InputMapper.swift         # Translation logic
│   │   └── VirtualControllerClient.swift
│   └── Resources/
│       └── DefaultMappings.json
│
├── VirtualGamepadDriver/            # DriverKit Extension (Phase 3)
│   ├── VirtualGamepadDriver.swift
│   ├── HIDReportDescriptor.swift
│   └── Info.plist
│
├── VirtualGamepadDaemon/            # Root daemon for IPC
│   └── main.swift
│
└── Tests/
    ├── HOTASReaderTests.swift
    └── InputMapperTests.swift
```

---

## Risk Assessment

| Risk | Likelihood | Impact | Mitigation |
|------|------------|--------|------------|
| Apple rejects DriverKit entitlement | Medium | High | Have hardware backup plan ready |
| GeForce NOW updates break compatibility | Low | Medium | Use standard Xbox HID profile |
| macOS update breaks driver | Low | High | Stay current with Karabiner updates |
| Input latency too high | Low | Medium | Optimize mapping code, use efficient IPC |
| T-Flight firmware variations | Low | Low | Support multiple product IDs |

---

## Estimated Timeline

| Phase | Duration | Dependencies |
|-------|----------|--------------|
| Phase 1: POC | 2 weeks | None |
| Phase 2: Mapping | 1 week | Phase 1 |
| Phase 3A: DriverKit | 4-8 weeks | Apple approval |
| Phase 3B: Karabiner | 2-3 weeks | Karabiner installed |
| Phase 3C: Hardware | 1-2 weeks | Hardware purchase |
| Phase 4: Integration | 1-2 weeks | Phase 2 + 3 |

**Realistic Total: 6-12 weeks** (depending on Apple approval time)

---

## REVISED Implementation Plan (Using WheelerHost-V1)

### New Recommended Approach: Adapt WheelerHost

Instead of building everything from scratch, we can leverage WheelerHost-V1's existing DriverKit infrastructure:

```
┌────────────────────────────────────────────────────────────────────┐
│  Your New App: ThrustmasterBridge                                  │
│  ┌─────────────────┐    ┌─────────────────┐    ┌────────────────┐ │
│  │ IOKit HID       │───▶│ Input Mapper    │───▶│ UDP Client     │ │
│  │ Client          │    │ HOTAS → Gamepad │    │ (localhost:    │ │
│  │ (Read T-Flight) │    │                 │    │  12000)        │ │
│  └─────────────────┘    └─────────────────┘    └────────────────┘ │
└────────────────────────────────────────────────────────────────────┘
                                                        │
                                                        ▼ UDP packets
┌────────────────────────────────────────────────────────────────────┐
│  WheelerHost-V1 (Pre-built)                                        │
│  ┌────────────────────┐    ┌─────────────────────────────────────┐ │
│  │ WheelerGamepad     │───▶│ WheelerGamepadDriver.dext           │ │
│  │ Daemon             │    │ (DriverKit System Extension)        │ │
│  │ (UDP → HID)        │    │                                     │ │
│  └────────────────────┘    └─────────────────────────────────────┘ │
└────────────────────────────────────────────────────────────────────┘
                                                        │
                                                        ▼
                                              macOS HID Subsystem
                                                        │
                                                        ▼
                                              GeForce NOW (sees Xbox controller!)
```

### Revised Phase Plan

#### Phase 1: Install & Test WheelerHost (1-2 days)

```bash
# Clone the repository
git clone https://github.com/Fooderapp/WheelerHost-V1.git
cd WheelerHost-V1/DriverKit

# One-command setup
./setup_complete_gamepad.py

# Test functionality
python3 wheeler_gamepad_client.py
```

#### Phase 2: Build HOTAS Reader (3-5 days)

Create a Swift/Python app that:
1. Reads T-Flight inputs via IOKit HID
2. Maps HOTAS axes/buttons to gamepad equivalents
3. Sends UDP packets to WheelerHost daemon

Using WheelerHost's Python client:
```python
from wheeler_gamepad_client import create_gamepad

gamepad = create_gamepad()

# Flight Simulator mapping
gamepad.set_stick("left", aileron, elevator)   # Primary flight controls
gamepad.set_stick("right", rudder, throttle)   # Rudder and throttle
```

#### Phase 3: Create Thrustmaster Bridge App (1 week)

Build a SwiftUI app that:
- Detects T-Flight connection
- Provides visual feedback of inputs
- Allows custom mapping configuration
- Runs WheelerHost daemon in background
- Auto-starts on login

### WheelerHost Entitlements (Already Configured!)

The project includes working entitlements:
```xml
<key>com.apple.developer.driverkit</key>
<true/>
<key>com.apple.developer.driverkit.family.hid.device</key>
<true/>
<key>com.apple.developer.driverkit.transport.hid</key>
<true/>
<key>com.apple.developer.driverkit.userclient-access</key>
<array>
    <string>J866WV5SP.com.alphacurve.WheelerHIDDriver</string>
</array>
```

### Comparison: WheelerHost vs Previous Approaches

| Feature | Previous Cross-Platform | WheelerHost DriverKit |
|---------|------------------------|----------------------|
| System Integration | Keyboard/mouse simulation | Native HID gamepad |
| Game Compatibility | Limited, app-specific | Universal Xbox controller |
| Latency | ~10-50ms | <1ms |
| Precision | Limited by key simulation | Full 16-bit analog |
| Force Feedback | Not supported | Ready for implementation |
| System Impact | High CPU usage | Minimal |
| Professional Quality | Proof of concept | Production ready |

---

## Conclusion

### Feasibility Verdict: ✅ Highly Feasible with Existing Solution!

The discovery of WheelerHost-V1 dramatically simplifies the project:

1. **No need to build DriverKit from scratch** - it's already done
2. **No organization Apple Developer account needed** - free account works
3. **Flight simulator examples included** - directly relevant to your use case
4. **Production-quality code** - not a proof of concept

### Recommended Path Forward

1. **Today**: Clone WheelerHost-V1 and run the setup script
2. **This week**: Build a simple Python script to read your T-Flight and send to WheelerHost
3. **Next week**: Polish into a proper macOS app with UI

### Why This Is Exciting

You identified a real problem, and it turns out someone else already built most of the solution! The WheelerHost project was designed for racing wheels and flight simulators - exactly your use case.

**Estimated time to working solution: 1-2 weeks** (down from 6-12 weeks!)

---

## References

- **[WheelerHost-V1 (KEY RESOURCE)](https://github.com/Fooderapp/WheelerHost-V1)** - Complete DriverKit gamepad solution
- [Apple Game Controller Framework](https://developer.apple.com/documentation/gamecontroller/)
- [GCVirtualController Documentation](https://developer.apple.com/documentation/gamecontroller/gcvirtualcontroller)
- [HIDDriverKit Documentation](https://developer.apple.com/documentation/hiddriverkit)
- [Karabiner-DriverKit-VirtualHIDDevice](https://github.com/pqrs-org/Karabiner-DriverKit-VirtualHIDDevice)
- [USB HID Usage Tables](https://usb.org/sites/default/files/hut1_4.pdf)
- [Requesting DriverKit Entitlements](https://developer.apple.com/documentation/driverkit/requesting_entitlements_for_driverkit_development)
- [foohid (Legacy Reference)](https://github.com/unbit/foohid)
