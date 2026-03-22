import Foundation
import IOKit
import IOKit.hid

// Xbox-style gamepad HID Report Descriptor
// This descriptor is designed to be recognized by macOS Game Controller framework
let reportDescriptor: [UInt8] = [
    0x05, 0x01,        // Usage Page (Generic Desktop Ctrls)
    0x09, 0x05,        // Usage (Game Pad)
    0xA1, 0x01,        // Collection (Application)

    // Left and Right Sticks
    0x09, 0x01,        //   Usage (Pointer)
    0xA1, 0x00,        //   Collection (Physical)
    0x09, 0x30,        //     Usage (X) - Left Stick X
    0x09, 0x31,        //     Usage (Y) - Left Stick Y
    0x15, 0x00,        //     Logical Minimum (0)
    0x26, 0xFF, 0x00,  //     Logical Maximum (255)
    0x75, 0x08,        //     Report Size (8)
    0x95, 0x02,        //     Report Count (2)
    0x81, 0x02,        //     Input (Data,Var,Abs)
    0xC0,              //   End Collection

    0x09, 0x01,        //   Usage (Pointer)
    0xA1, 0x00,        //   Collection (Physical)
    0x09, 0x32,        //     Usage (Z) - Right Stick X
    0x09, 0x35,        //     Usage (Rz) - Right Stick Y
    0x15, 0x00,        //     Logical Minimum (0)
    0x26, 0xFF, 0x00,  //     Logical Maximum (255)
    0x75, 0x08,        //     Report Size (8)
    0x95, 0x02,        //     Report Count (2)
    0x81, 0x02,        //     Input (Data,Var,Abs)
    0xC0,              //   End Collection

    // Triggers
    0x05, 0x02,        //   Usage Page (Simulation Controls)
    0x09, 0xC5,        //     Usage (Brake) - Left Trigger
    0x09, 0xC4,        //     Usage (Accelerator) - Right Trigger
    0x15, 0x00,        //     Logical Minimum (0)
    0x26, 0xFF, 0x00,  //     Logical Maximum (255)
    0x75, 0x08,        //     Report Size (8)
    0x95, 0x02,        //     Report Count (2)
    0x81, 0x02,        //     Input (Data,Var,Abs)

    // Buttons (16 buttons)
    0x05, 0x09,        //   Usage Page (Button)
    0x19, 0x01,        //   Usage Minimum (Button 1)
    0x29, 0x10,        //   Usage Maximum (Button 16)
    0x15, 0x00,        //   Logical Minimum (0)
    0x25, 0x01,        //   Logical Maximum (1)
    0x75, 0x01,        //   Report Size (1)
    0x95, 0x10,        //   Report Count (16)
    0x81, 0x02,        //   Input (Data,Var,Abs)

    // Hat switch (D-pad)
    0x05, 0x01,        //   Usage Page (Generic Desktop Ctrls)
    0x09, 0x39,        //   Usage (Hat switch)
    0x15, 0x00,        //   Logical Minimum (0)
    0x25, 0x07,        //   Logical Maximum (7)
    0x35, 0x00,        //   Physical Minimum (0)
    0x46, 0x3B, 0x01,  //   Physical Maximum (315)
    0x65, 0x14,        //   Unit (Eng Rot:Angular Pos)
    0x75, 0x04,        //   Report Size (4)
    0x95, 0x01,        //   Report Count (1)
    0x81, 0x42,        //   Input (Data,Var,Abs,Null)

    // Padding for hat switch
    0x75, 0x04,        //   Report Size (4)
    0x95, 0x01,        //   Report Count (1)
    0x81, 0x01,        //   Input (Const)

    0xC0               // End Collection
]

// Gamepad report structure (must match descriptor above)
struct GamepadReport {
    var leftStickX: UInt8 = 128     // 0-255, center 128
    var leftStickY: UInt8 = 128
    var rightStickX: UInt8 = 128
    var rightStickY: UInt8 = 128
    var leftTrigger: UInt8 = 0      // 0-255
    var rightTrigger: UInt8 = 0
    var buttons: UInt16 = 0         // 16 button bits
    var hatSwitch: UInt8 = 0x0F     // 0-7 directions, 0x0F = center/null
}

print("=== Virtual Gamepad Test ===")
print("Creating virtual Xbox-style gamepad via IOHIDUserDevice...")

// Device properties
let properties: [String: Any] = [
    kIOHIDVendorIDKey as String: 0x045E,          // Microsoft vendor ID
    kIOHIDProductIDKey as String: 0x028E,          // Xbox 360 controller
    kIOHIDProductKey as String: "Virtual Xbox Controller",
    kIOHIDManufacturerKey as String: "ThrustMacos Bridge",
    kIOHIDTransportKey as String: "USB",
    kIOHIDVersionNumberKey as String: 0x0110,
    kIOHIDCountryCodeKey as String: 0,
    kIOHIDLocationIDKey as String: 0x99000000,
    kIOHIDSerialNumberKey as String: "THRUSTMACOS001",
    kIOHIDReportDescriptorKey as String: Data(reportDescriptor),
]

guard let device = IOHIDUserDeviceCreate(kCFAllocatorDefault, properties as CFDictionary) else {
    print("ERROR: Failed to create IOHIDUserDevice")
    print("This may require running without App Sandbox or with elevated permissions.")
    exit(1)
}

print("Virtual gamepad created successfully!")
print("Check System Settings > Game Controllers now.")
print("")
print("Sending neutral state, then cycling inputs for 60 seconds...")
print("Press Ctrl+C to stop.\n")

// Schedule with run loop for callbacks
IOHIDUserDeviceScheduleWithRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)

var report = GamepadReport()
var phase: Double = 0

// Send reports periodically
let timer = Timer.scheduledTimer(withTimeInterval: 1.0/60.0, repeats: true) { _ in
    phase += 0.03

    // Gentle stick movement to show it's alive
    report.leftStickX = UInt8(128 + Int(sin(phase) * 30))
    report.leftStickY = UInt8(128 + Int(cos(phase) * 30))
    report.rightStickX = 128
    report.rightStickY = 128
    report.leftTrigger = 0
    report.rightTrigger = 0
    report.buttons = 0
    report.hatSwitch = 0x0F  // center/null

    // Send HID report
    var reportCopy = report
    let result = withUnsafePointer(to: &reportCopy) { ptr in
        IOHIDUserDeviceHandleReport(device, ptr, MemoryLayout<GamepadReport>.size)
    }

    if result != kIOReturnSuccess && Int(phase * 100) % 300 == 0 {
        print("Warning: Report send returned \(result)")
    }

    if Int(phase * 100) % 200 == 0 {
        let lx = report.leftStickX
        let ly = report.leftStickY
        print("\r  LStick:(\(lx),\(ly)) RStick:(128,128) LT:0 RT:0 Btns:0x0000 Hat:center    ", terminator: "")
        fflush(stdout)
    }
}

// Run for 60 seconds
DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
    timer.invalidate()
    print("\n\nDone! Virtual gamepad test complete.")
    IOHIDUserDeviceUnscheduleFromRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
    exit(0)
}

// Handle Ctrl+C
signal(SIGINT) { _ in
    print("\n\nStopped by user.")
    exit(0)
}

CFRunLoopRun()
