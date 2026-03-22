# ThrustMacos Build Issues & Required Fixes

## Summary

The ThrustMacos project has been created with all necessary Swift files. Since we're in a Linux VM environment without Xcode, I've done a code review to identify potential issues you'll encounter when building on your Mac.

## Project Structure (Verified)

```
ThrustMacos/
├── ThrustMacos.xcodeproj/
└── ThrustMacos/
    ├── ThrustMacosApp.swift      ✓ Entry point
    ├── ContentView.swift          ✓ Main UI
    ├── Core/
    │   └── ThrustmasterBridge.swift  ✓ Main controller
    ├── HID/
    │   └── TFlightHIDReader.swift    ✓ IOKit HID reader
    ├── Mapping/
    │   └── InputMapper.swift         ✓ Input mapper
    └── Network/
        └── WheelerUDPClient.swift     ✓ UDP client
```

## Critical Issue #1: App Sandbox Blocking IOKit & Network

**Problem:** The project has `ENABLE_APP_SANDBOX = YES` in build settings. This will:
- Block IOKit HID access (required for reading T-Flight)
- Block network connections (required for UDP to WheelerHost daemon)

**Fix:** In Xcode:
1. Select the ThrustMacos target
2. Go to "Signing & Capabilities" tab
3. Remove the "App Sandbox" capability entirely
   - Or add specific entitlements (not recommended for this use case)

Alternatively, create an entitlements file with:
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <false/>
</dict>
</plist>
```

## Critical Issue #2: Missing IOKit Framework Link

**Problem:** The TFlightHIDReader uses IOKit but the framework may not be linked.

**Fix:** In Xcode:
1. Select the ThrustMacos target
2. Go to "Build Phases" tab
3. Expand "Link Binary With Libraries"
4. Click "+" and add:
   - `IOKit.framework`

## Potential Issue #3: Swift Concurrency & @MainActor

**Problem:** The project uses `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` which is a newer Swift 6 feature. The code is written with explicit `@MainActor` annotations which should work, but there might be warnings about:
- `nonisolated` functions in the delegate extension
- Task dispatching patterns

**Likely OK:** The code uses proper `Task { @MainActor in ... }` patterns for delegate callbacks.

## Potential Issue #4: MockWheelerUDPClient Inheritance

**Problem:** `MockWheelerUDPClient` overrides `isConnected` and `statusDescription` but they're not marked as `override var` properly because the base class uses `private(set)`.

**Fix:** In `WheelerUDPClient.swift`, the mock class overrides work because:
- `isConnected` override returns `true` (computed property overriding stored property - OK in Swift)
- `statusDescription` override works similarly

This should compile but if you get errors, change base class to:
```swift
private(set) var isConnected = false  // Keep as-is
var statusDescription: String { ... } // Already computed, OK
```

## Testing Steps After Build

1. **Build the project** in Xcode (Cmd+B)
2. **Run in Mock Mode first:**
   - Launch the app
   - Check "Mock Mode" toggle
   - Click "Start Bridge"
   - Verify the visualizations animate smoothly
   - Check console for mock packet logs

3. **Test with real hardware:**
   - Uncheck "Mock Mode"
   - Connect T-Flight HOTAS via USB
   - Start Wheeler daemon on localhost:12000
   - Click "Start Bridge"
   - Verify T-Flight shows "Connected"
   - Move joystick and verify visualization updates

## Next Steps After Successful Build

1. **Install WheelerHost:**
   - Clone: https://github.com/Fooderapp/WheelerHost-V1
   - Build and install the DriverKit extension
   - Run WheelerGamepadDaemon

2. **Test End-to-End:**
   - T-Flight -> ThrustMacos -> UDP -> WheelerDaemon -> Virtual Gamepad
   - Verify in System Settings > Game Controllers

3. **Test with GeForce NOW:**
   - Launch GeForce NOW
   - Verify virtual controller is detected
   - Test in a game!
