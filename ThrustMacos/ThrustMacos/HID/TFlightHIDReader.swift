//
//  TFlightHIDReader.swift
//  ThrustMacos
//
//  Reads input from Thrustmaster T-Flight HOTAS via IOKit HID
//

import Foundation
import IOKit
import IOKit.hid

/// Raw input state from the T-Flight HOTAS
struct TFlightInputState: Equatable {
    // Main joystick axes (0-255, center at 128)
    var joystickX: Int = 128      // Roll (left/right)
    var joystickY: Int = 128      // Pitch (forward/back)
    var twist: Int = 128          // Yaw/Rudder (twist)
    var throttle: Int = 128       // Throttle lever (0=full, 255=idle typically)

    // Buttons (directly from HID reports)
    var buttons: UInt32 = 0

    // Hat switch / D-pad (0=N, 1=NE, ..., 7=NW, 15=center)
    var hatSwitch: Int = 15

    // Connection status
    var isConnected: Bool = false
}

/// Thrustmaster T-Flight vendor/product IDs
enum ThrustmasterDevice {
    static let vendorID: Int = 0x044F
    static let productID_StickX: Int = 0xB107    // T.Flight Stick X
    static let productID_HotasX: Int = 0xB108    // T-Flight Hotas X
    static let productID_Hotas4: Int = 0xB67B    // T-Flight Hotas 4
    static let productID_HotasOne: Int = 0xB68C  // T-Flight Hotas One

    // Usage page/usage for joysticks
    static let usagePageGenericDesktop: Int = 0x01
    static let usageJoystick: Int = 0x04
    static let usageGamepad: Int = 0x05
}

/// Delegate protocol for receiving T-Flight input updates
protocol TFlightHIDReaderDelegate: AnyObject {
    func tflightDidConnect(_ reader: TFlightHIDReader)
    func tflightDidDisconnect(_ reader: TFlightHIDReader)
    func tflightDidUpdateState(_ reader: TFlightHIDReader, state: TFlightInputState)
}

/// Reads HID input from Thrustmaster T-Flight HOTAS controllers
class TFlightHIDReader {

    // MARK: - Properties

    weak var delegate: TFlightHIDReaderDelegate?

    private var hidManager: IOHIDManager?
    private var connectedDevice: IOHIDDevice?
    private(set) var currentState = TFlightInputState()
    private(set) var isRunning = false

    // Mock mode for testing without hardware
    private(set) var isMockMode = false
    private var mockTimer: Timer?

    // MARK: - Initialization

    init() {}

    deinit {
        stop()
    }

    // MARK: - Public Methods

    /// Start listening for T-Flight HID devices
    func start() {
        guard !isRunning else { return }

        // Create HID Manager
        hidManager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))

        guard let manager = hidManager else {
            print("❌ Failed to create IOHIDManager")
            return
        }

        // Create matching dictionaries for Thrustmaster devices
        let matchingDicts = createMatchingDictionaries()
        IOHIDManagerSetDeviceMatchingMultiple(manager, matchingDicts as CFArray)

        // Set up callbacks
        let context = Unmanaged.passUnretained(self).toOpaque()

        IOHIDManagerRegisterDeviceMatchingCallback(manager, deviceMatchedCallback, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, deviceRemovedCallback, context)
        IOHIDManagerRegisterInputValueCallback(manager, inputValueCallback, context)

        // Schedule with run loop
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)

        // Open the manager
        let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if result != kIOReturnSuccess {
            print("❌ Failed to open IOHIDManager: \(result)")
            return
        }

        isRunning = true
        print("✅ TFlightHIDReader started, waiting for device...")
    }

    /// Stop listening for HID devices
    func stop() {
        guard isRunning else { return }

        stopMockMode()

        if let manager = hidManager {
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        }

        hidManager = nil
        connectedDevice = nil
        currentState = TFlightInputState()
        isRunning = false

        print("🛑 TFlightHIDReader stopped")
    }

    /// Start mock mode for testing without hardware
    func startMockMode() {
        guard !isMockMode else { return }

        isMockMode = true
        currentState.isConnected = true

        print("🎭 Starting mock mode for T-Flight")
        delegate?.tflightDidConnect(self)

        // Simulate periodic input changes
        mockTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.generateMockInput()
        }
    }

    /// Stop mock mode
    func stopMockMode() {
        guard isMockMode else { return }

        mockTimer?.invalidate()
        mockTimer = nil
        isMockMode = false
        currentState.isConnected = false

        print("🎭 Mock mode stopped")
        delegate?.tflightDidDisconnect(self)
    }

    // MARK: - Private Methods

    private func createMatchingDictionaries() -> [NSDictionary] {
        var dicts: [NSDictionary] = []

        // Match T.Flight Stick X (Leo's device: 0xB107)
        dicts.append([
            kIOHIDVendorIDKey: ThrustmasterDevice.vendorID,
            kIOHIDProductIDKey: ThrustmasterDevice.productID_StickX
        ])

        // Match T-Flight Hotas X
        dicts.append([
            kIOHIDVendorIDKey: ThrustmasterDevice.vendorID,
            kIOHIDProductIDKey: ThrustmasterDevice.productID_HotasX
        ])

        // Match T-Flight Hotas 4
        dicts.append([
            kIOHIDVendorIDKey: ThrustmasterDevice.vendorID,
            kIOHIDProductIDKey: ThrustmasterDevice.productID_Hotas4
        ])

        // Match T-Flight Hotas One
        dicts.append([
            kIOHIDVendorIDKey: ThrustmasterDevice.vendorID,
            kIOHIDProductIDKey: ThrustmasterDevice.productID_HotasOne
        ])

        // Also match any Thrustmaster joystick
        dicts.append([
            kIOHIDVendorIDKey: ThrustmasterDevice.vendorID,
            kIOHIDDeviceUsagePageKey: ThrustmasterDevice.usagePageGenericDesktop,
            kIOHIDDeviceUsageKey: ThrustmasterDevice.usageJoystick
        ])

        return dicts
    }

    fileprivate func handleDeviceMatched(_ device: IOHIDDevice) {
        connectedDevice = device
        currentState.isConnected = true

        // Get device info
        let productName = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "Unknown"
        let vendorID = IOHIDDeviceGetProperty(device, kIOHIDVendorIDKey as CFString) as? Int ?? 0
        let productID = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int ?? 0

        print("✅ T-Flight connected: \(productName) (VID: 0x\(String(vendorID, radix: 16)), PID: 0x\(String(productID, radix: 16)))")

        delegate?.tflightDidConnect(self)
    }

    fileprivate func handleDeviceRemoved(_ device: IOHIDDevice) {
        if connectedDevice == device {
            connectedDevice = nil
            currentState = TFlightInputState()

            print("❌ T-Flight disconnected")
            delegate?.tflightDidDisconnect(self)
        }
    }

    fileprivate func handleInputValue(_ value: IOHIDValue) {
        guard currentState.isConnected || isMockMode else { return }

        let element = IOHIDValueGetElement(value)
        let usagePage = IOHIDElementGetUsagePage(element)
        let usage = IOHIDElementGetUsage(element)
        let intValue = IOHIDValueGetIntegerValue(value)

        var stateChanged = false

        switch usagePage {
        case 0x01: // Generic Desktop
            switch usage {
            case 0x30: // X axis (Roll)
                if currentState.joystickX != intValue {
                    currentState.joystickX = intValue
                    stateChanged = true
                }
            case 0x31: // Y axis (Pitch)
                if currentState.joystickY != intValue {
                    currentState.joystickY = intValue
                    stateChanged = true
                }
            case 0x32, // Z axis (Twist/Yaw on some T-Flight variants)
                 0x35: // Rz axis (Twist/Yaw on T.Flight Stick X b106)
                if currentState.twist != intValue {
                    currentState.twist = intValue
                    stateChanged = true
                }
            case 0x36: // Slider axis (Throttle on T.Flight Stick X b106)
                if currentState.throttle != intValue {
                    currentState.throttle = intValue
                    stateChanged = true
                }
            case 0x39: // Hat switch
                if currentState.hatSwitch != intValue {
                    currentState.hatSwitch = intValue
                    stateChanged = true
                }
            default:
                break
            }

        case 0x09: // Button page
            let buttonMask = UInt32(1 << (usage - 1))
            if intValue != 0 {
                currentState.buttons |= buttonMask
            } else {
                currentState.buttons &= ~buttonMask
            }
            stateChanged = true

        default:
            break
        }

        if stateChanged {
            delegate?.tflightDidUpdateState(self, state: currentState)
        }
    }

    // MARK: - Mock Input Generation

    private var mockPhase: Double = 0

    private func generateMockInput() {
        mockPhase += 0.02

        // Generate smooth sinusoidal movements for testing
        let joystickX = 128 + Int(sin(mockPhase) * 100)
        let joystickY = 128 + Int(cos(mockPhase * 0.7) * 80)
        let twist = 128 + Int(sin(mockPhase * 0.5) * 60)
        let throttle = 128 + Int(sin(mockPhase * 0.3) * 127)

        // Cycle through buttons periodically
        let buttonIndex = Int(mockPhase / 2) % 12
        let buttons = UInt32(1 << buttonIndex)

        // Cycle hat switch (0-7 = directions, 15 = center)
        let hatRaw = Int(mockPhase / 0.5) % 9
        let hatSwitch = hatRaw == 8 ? 15 : hatRaw

        currentState.joystickX = max(0, min(255, joystickX))
        currentState.joystickY = max(0, min(255, joystickY))
        currentState.twist = max(0, min(255, twist))
        currentState.throttle = max(0, min(255, throttle))
        currentState.buttons = buttons
        currentState.hatSwitch = hatSwitch

        delegate?.tflightDidUpdateState(self, state: currentState)
    }
}

// MARK: - C Callbacks

private func deviceMatchedCallback(context: UnsafeMutableRawPointer?, result: IOReturn, sender: UnsafeMutableRawPointer?, device: IOHIDDevice) {
    guard let context = context else { return }
    let reader = Unmanaged<TFlightHIDReader>.fromOpaque(context).takeUnretainedValue()
    reader.handleDeviceMatched(device)
}

private func deviceRemovedCallback(context: UnsafeMutableRawPointer?, result: IOReturn, sender: UnsafeMutableRawPointer?, device: IOHIDDevice) {
    guard let context = context else { return }
    let reader = Unmanaged<TFlightHIDReader>.fromOpaque(context).takeUnretainedValue()
    reader.handleDeviceRemoved(device)
}

private func inputValueCallback(context: UnsafeMutableRawPointer?, result: IOReturn, sender: UnsafeMutableRawPointer?, value: IOHIDValue) {
    guard let context = context else { return }
    let reader = Unmanaged<TFlightHIDReader>.fromOpaque(context).takeUnretainedValue()
    reader.handleInputValue(value)
}
