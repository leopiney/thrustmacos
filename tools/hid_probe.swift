import Foundation
import IOKit
import IOKit.hid

// Probe all HID devices and look for Thrustmaster
let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))

// Match Thrustmaster vendor
let matchDict: [String: Any] = [
    kIOHIDVendorIDKey as String: 0x044F
]
IOHIDManagerSetDeviceMatching(manager, matchDict as CFDictionary)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)

let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
if result != kIOReturnSuccess {
    print("ERROR: Failed to open HID Manager: \(result)")
    exit(1)
}

// Get matched devices
if let deviceSet = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> {
    print("Found \(deviceSet.count) Thrustmaster device(s):\n")

    for device in deviceSet {
        let product = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "Unknown"
        let vendor = IOHIDDeviceGetProperty(device, kIOHIDVendorIDKey as CFString) as? Int ?? 0
        let productID = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int ?? 0
        let manufacturer = IOHIDDeviceGetProperty(device, kIOHIDManufacturerKey as CFString) as? String ?? "Unknown"

        print("Device: \(product)")
        print("  Manufacturer: \(manufacturer)")
        print("  Vendor ID:  0x\(String(vendor, radix: 16, uppercase: true))")
        print("  Product ID: 0x\(String(productID, radix: 16, uppercase: true))")

        // Get all elements
        if let elements = IOHIDDeviceCopyMatchingElements(device, nil, IOOptionBits(kIOHIDOptionsTypeNone)) as? [IOHIDElement] {
            print("  Elements: \(elements.count)")
            print("")
            print("  Axes and Buttons:")
            for element in elements {
                let usagePage = IOHIDElementGetUsagePage(element)
                let usage = IOHIDElementGetUsage(element)
                let logMin = IOHIDElementGetLogicalMin(element)
                let logMax = IOHIDElementGetLogicalMax(element)
                let type = IOHIDElementGetType(element)

                var typeName = ""
                switch type {
                case kIOHIDElementTypeInput_Misc: typeName = "Misc"
                case kIOHIDElementTypeInput_Button: typeName = "Button"
                case kIOHIDElementTypeInput_Axis: typeName = "Axis"
                case kIOHIDElementTypeOutput: typeName = "Output"
                case kIOHIDElementTypeFeature: typeName = "Feature"
                case kIOHIDElementTypeCollection: typeName = "Collection"
                default: typeName = "Type(\(type))"
                }

                if usagePage == 0x01 { // Generic Desktop
                    var usageName = "Unknown(0x\(String(usage, radix: 16)))"
                    switch usage {
                    case 0x30: usageName = "X (Roll)"
                    case 0x31: usageName = "Y (Pitch)"
                    case 0x32: usageName = "Z (Throttle)"
                    case 0x33: usageName = "Rx"
                    case 0x34: usageName = "Ry"
                    case 0x35: usageName = "Rz (Twist)"
                    case 0x36: usageName = "Slider"
                    case 0x37: usageName = "Dial"
                    case 0x39: usageName = "Hat Switch"
                    case 0x01: usageName = "Pointer"
                    case 0x04: usageName = "Joystick"
                    case 0x05: usageName = "Game Pad"
                    default: break
                    }
                    print("    [\(typeName)] GenericDesktop: \(usageName)  range: \(logMin)..\(logMax)")
                } else if usagePage == 0x09 { // Button
                    print("    [\(typeName)] Button \(usage)  range: \(logMin)..\(logMax)")
                }
            }
        }
    }
} else {
    print("No Thrustmaster devices found!")
}

IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
