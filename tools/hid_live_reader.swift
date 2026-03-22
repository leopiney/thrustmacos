import Foundation
import IOKit
import IOKit.hid

// Live input reader for T.Flight Stick X
// Reads real-time input for 10 seconds and prints changes

var lastState: [String: Int] = [:]

func usageName(page: UInt32, usage: UInt32) -> String? {
    if page == 0x01 {
        switch usage {
        case 0x30: return "X (Roll)"
        case 0x31: return "Y (Pitch)"
        case 0x32: return "Z (Throttle)"
        case 0x35: return "Rz (Twist)"
        case 0x39: return "Hat"
        default: return nil
        }
    } else if page == 0x09 {
        return "Btn\(usage)"
    }
    return nil
}

let inputCallback: IOHIDValueCallback = { context, result, sender, value in
    let element = IOHIDValueGetElement(value)
    let usagePage = IOHIDElementGetUsagePage(element)
    let usage = IOHIDElementGetUsage(element)
    let intValue = IOHIDValueGetIntegerValue(value)

    guard let name = usageName(page: UInt32(usagePage), usage: UInt32(usage)) else { return }

    let key = "\(usagePage):\(usage)"
    if lastState[key] != intValue {
        lastState[key] = intValue

        // Build compact status line
        let roll = lastState["1:48"] ?? 128
        let pitch = lastState["1:49"] ?? 128
        let throttle = lastState["1:50"] ?? 128
        let twist = lastState["1:53"] ?? 128
        let hat = lastState["1:57"] ?? 0

        var buttons: [Int] = []
        for i in 1...13 {
            if lastState["9:\(i)"] == 1 { buttons.append(i) }
        }

        let btnStr = buttons.isEmpty ? "none" : buttons.map { String($0) }.joined(separator: ",")
        print("\r  Roll:\(String(format: "%3d", roll)) Pitch:\(String(format: "%3d", pitch)) Throttle:\(String(format: "%3d", throttle)) Twist:\(String(format: "%3d", twist)) Hat:\(hat) Btns:[\(btnStr)]    ", terminator: "")
        fflush(stdout)
    }
}

let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
let matchDict: [String: Any] = [
    kIOHIDVendorIDKey as String: 0x044F,
    kIOHIDProductIDKey as String: 0xB107
]
IOHIDManagerSetDeviceMatching(manager, matchDict as CFDictionary)

let context = UnsafeMutableRawPointer(bitPattern: 1)
IOHIDManagerRegisterInputValueCallback(manager, inputCallback, context)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)

let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
if result != kIOReturnSuccess {
    print("ERROR: Failed to open HID Manager")
    exit(1)
}

print("=== T.Flight Stick X Live Input Reader ===")
print("Move the stick, buttons, throttle to see values.")
print("Will run for 15 seconds...\n")

// Run for 15 seconds
DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
    print("\n\nDone! Input reading complete.")
    IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    exit(0)
}

CFRunLoopRun()
