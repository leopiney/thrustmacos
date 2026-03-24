//
//  InputMapper.swift
//  ThrustMacos
//
//  Maps T-Flight HOTAS inputs to standard gamepad format
//

import Foundation

/// Xbox-style gamepad button flags (matching WheelerHost protocol)
struct GamepadButton: OptionSet {
    let rawValue: UInt32

    static let a            = GamepadButton(rawValue: 0x0001)
    static let b            = GamepadButton(rawValue: 0x0002)
    static let x            = GamepadButton(rawValue: 0x0004)
    static let y            = GamepadButton(rawValue: 0x0008)
    static let leftBumper   = GamepadButton(rawValue: 0x0010)
    static let rightBumper  = GamepadButton(rawValue: 0x0020)
    static let back         = GamepadButton(rawValue: 0x0040)
    static let start        = GamepadButton(rawValue: 0x0080)
    static let leftStick    = GamepadButton(rawValue: 0x0100)
    static let rightStick   = GamepadButton(rawValue: 0x0200)
    static let guide        = GamepadButton(rawValue: 0x0400)
    static let dpadUp       = GamepadButton(rawValue: 0x0800)
    static let dpadDown     = GamepadButton(rawValue: 0x1000)
    static let dpadLeft     = GamepadButton(rawValue: 0x2000)
    static let dpadRight    = GamepadButton(rawValue: 0x4000)
}

/// Semantic gamepad state — used for UI display and internal processing.
/// The HID report builder converts this to raw bytes for the virtual controller.
struct GamepadState: Equatable {
    // Triggers (0.0 to 1.0)
    var leftTrigger: Float = 0.0       // LT
    var rightTrigger: Float = 0.0      // RT

    // Standard gamepad buttons (bits 0-9 = action buttons, bits 10-13 = d-pad)
    var buttons: UInt32 = 0

    // Analog sticks (-1.0 to 1.0)
    var leftStickX: Float = 0.0
    var leftStickY: Float = 0.0
    var rightStickX: Float = 0.0
    var rightStickY: Float = 0.0

    // Legacy aliases for UI compatibility
    var throttle: Float { rightTrigger }
    var brake: Float { leftTrigger }
    var steeringAngle: Float = 0.0     // For UI display only

    func isPressed(_ button: GamepadButton) -> Bool {
        return (buttons & button.rawValue) != 0
    }

    mutating func setButton(_ button: GamepadButton, pressed: Bool) {
        if pressed {
            buttons |= button.rawValue
        } else {
            buttons &= ~button.rawValue
        }
    }
}

// MARK: - Raw HID Report (9 bytes, sent to daemon/driver)

/// Raw 9-byte HID report matching the virtual Xbox controller's HID descriptor.
/// The driver and daemon are dumb passthrough — all mapping logic is here.
///
/// Byte layout (confirmed working with gamepad testers):
///   0: Left Stick X   (0-255, 128=center)  — HID X
///   1: Left Stick Y   (0-255, 128=center)  — HID Y
///   2: Left Trigger    (0-255, 0=released)  — HID Z
///   3: Right Trigger   (0-255, 0=released)  — HID Rz
///   4: Right Stick X   (0-255, 128=center)  — HID Brake
///   5: Right Stick Y   (0-255, 128=center)  — HID Accelerator
///   6-7: Buttons       (16-bit, 1=A 2=B 3=X 4=Y 5=LB 6=RB 7=Back 8=Start 9=LSB 10=RSB 11=Guide)
///   8: Hat switch      (lower 4 bits: 0-7=direction, 0xF=center)
struct XboxHIDReport {
    static let size = 9

    static let neutral: XboxHIDReport = XboxHIDReport()

    var leftStickX: UInt8 = 128
    var leftStickY: UInt8 = 128
    var leftTrigger: UInt8 = 0
    var rightTrigger: UInt8 = 0
    var rightStickX: UInt8 = 128
    var rightStickY: UInt8 = 128
    var buttons: UInt16 = 0
    var hatSwitch: UInt8 = 0x0F  // center

    /// Build from semantic GamepadState
    static func from(_ state: GamepadState) -> XboxHIDReport {
        var report = XboxHIDReport()

        // Sticks: float -1..1 → uint8 0..255 (128 = center)
        report.leftStickX  = floatToStick(state.leftStickX)
        report.leftStickY  = floatToStick(state.leftStickY)
        report.rightStickX = floatToStick(state.rightStickX)
        report.rightStickY = floatToStick(state.rightStickY)

        // Triggers: float 0..1 → uint8 0..255
        report.leftTrigger  = floatToTrigger(state.leftTrigger)
        report.rightTrigger = floatToTrigger(state.rightTrigger)

        // Buttons: keep all bits including d-pad (11-14) as buttons 12-15
        report.buttons = UInt16(state.buttons & 0x7FFF)

        // D-pad: also send as hat switch value (belt-and-suspenders)
        report.hatSwitch = dpadToHat(state.buttons)

        return report
    }

    /// Serialize to 9 raw bytes for UDP transmission
    func toData() -> Data {
        var data = Data(count: XboxHIDReport.size)
        data[0] = leftStickX
        data[1] = leftStickY
        data[2] = leftTrigger
        data[3] = rightTrigger
        data[4] = rightStickX
        data[5] = rightStickY
        data[6] = UInt8(buttons & 0xFF)
        data[7] = UInt8((buttons >> 8) & 0xFF)
        data[8] = hatSwitch
        return data
    }

    // MARK: - Conversion Helpers

    private static func floatToStick(_ value: Float) -> UInt8 {
        let clamped = max(-1.0, min(1.0, value))
        return UInt8(((clamped + 1.0) * 0.5 * 255.0).rounded())
    }

    private static func floatToTrigger(_ value: Float) -> UInt8 {
        let clamped = max(0.0, min(1.0, value))
        return UInt8((clamped * 255.0).rounded())
    }

    private static func dpadToHat(_ buttons: UInt32) -> UInt8 {
        let up    = (buttons & GamepadButton.dpadUp.rawValue) != 0
        let down  = (buttons & GamepadButton.dpadDown.rawValue) != 0
        let left  = (buttons & GamepadButton.dpadLeft.rawValue) != 0
        let right = (buttons & GamepadButton.dpadRight.rawValue) != 0

        if up && right { return 1 }       // NE
        if up && left  { return 7 }       // NW
        if down && right { return 3 }     // SE
        if down && left { return 5 }      // SW
        if up    { return 0 }             // N
        if right { return 2 }             // E
        if down  { return 4 }             // S
        if left  { return 6 }             // W
        return 0x0F                       // Center
    }
}

/// Mapping configuration for T-Flight to Gamepad conversion
struct MappingConfiguration {
    // Axis mappings
    var invertPitch: Bool = false
    var invertRoll: Bool = false
    var invertYaw: Bool = false
    var invertThrottle: Bool = true    // T-Flight throttle is often inverted (0 = full)

    // Dead zones (0.0 to 1.0)
    var joystickDeadZone: Float = 0.05
    var twistDeadZone: Float = 0.08
    var throttleDeadZone: Float = 0.02

    // Sensitivity curves (1.0 = linear)
    var joystickSensitivity: Float = 1.0
    var twistSensitivity: Float = 1.0

    // Steering angle range for racing games
    var maxSteeringAngle: Float = 900.0

    // Button mappings (T-Flight button index -> GamepadButton)
    var buttonMappings: [Int: GamepadButton] = [
        1: .a,              // B1 → A
        2: .b,              // B2 → B
        3: .x,              // B3 → X
        4: .y,              // B4 → Y
        5: .leftBumper,     // B5 → LB
        6: .rightBumper,    // B6 → RB
        9: .leftStick,      // B9 → Click L stick
        10: .rightStick,    // B10 → Click R stick
        11: .back,          // B11 → View button
        12: .start,         // B12 → Menu button
    ]

    static let `default` = MappingConfiguration()

    static let flightSim = MappingConfiguration(
        invertPitch: true,
        invertThrottle: true,
        joystickDeadZone: 0.03,
        twistDeadZone: 0.05
    )

    static let racingGame = MappingConfiguration(
        invertThrottle: true,
        maxSteeringAngle: 450.0
    )
}

/// Maps T-Flight input to gamepad state
class InputMapper {

    // MARK: - Properties

    var configuration: MappingConfiguration

    // MARK: - Initialization

    init(configuration: MappingConfiguration = .default) {
        self.configuration = configuration
    }

    // MARK: - Mapping

    /// Convert T-Flight input state to gamepad state
    func map(_ input: TFlightInputState) -> GamepadState {
        var output = GamepadState()

        // Map joystick X (Roll) -> Left Stick X / Steering
        let rollNormalized = normalizeAxis(
            value: input.joystickX,
            center: 128,
            range: 127,
            deadZone: configuration.joystickDeadZone,
            invert: configuration.invertRoll,
            sensitivity: configuration.joystickSensitivity
        )
        output.leftStickX = rollNormalized
        output.steeringAngle = rollNormalized * configuration.maxSteeringAngle

        // Map joystick Y (Pitch) -> Left Stick Y
        let pitchNormalized = normalizeAxis(
            value: input.joystickY,
            center: 128,
            range: 127,
            deadZone: configuration.joystickDeadZone,
            invert: configuration.invertPitch,
            sensitivity: configuration.joystickSensitivity
        )
        output.leftStickY = pitchNormalized

        // Map twist (Yaw) -> L2/R2 triggers
        // Center (0.5 raw / 0.0 normalized) = no trigger
        // Positive (toward 1.0) = L2, Negative (toward 0.0) = R2
        let yawNormalized = normalizeAxis(
            value: input.twist,
            center: 128,
            range: 127,
            deadZone: configuration.twistDeadZone,
            invert: configuration.invertYaw,
            sensitivity: configuration.twistSensitivity
        )
        if yawNormalized > 0 {
            output.leftTrigger = yawNormalized    // LT
            output.rightTrigger = 0.0
        } else if yawNormalized < 0 {
            output.rightTrigger = -yawNormalized  // RT
            output.leftTrigger = 0.0
        } else {
            output.leftTrigger = 0.0
            output.rightTrigger = 0.0
        }

        // Map throttle lever -> Right Stick X (full left = 0%, full right = 100%)
        let throttleNormalized = normalizeThrottle(
            value: input.throttle,
            invert: configuration.invertThrottle,
            deadZone: configuration.throttleDeadZone
        )
        output.rightStickX = throttleNormalized * 2.0 - 1.0  // Convert 0-1 to -1 to 1

        // Map buttons
        output.buttons = mapButtons(input.buttons)

        // Map hat switch to D-pad
        output.buttons |= mapHatSwitch(input.hatSwitch)

        return output
    }

    // MARK: - Private Helpers

    /// Normalize a centered axis value to -1.0 to 1.0
    private func normalizeAxis(
        value: Int,
        center: Int,
        range: Int,
        deadZone: Float,
        invert: Bool,
        sensitivity: Float
    ) -> Float {
        // Convert to -1.0 to 1.0
        var normalized = Float(value - center) / Float(range)

        // Clamp
        normalized = max(-1.0, min(1.0, normalized))

        // Apply dead zone
        if abs(normalized) < deadZone {
            normalized = 0.0
        } else {
            // Rescale to use full range outside dead zone
            let sign: Float = normalized > 0 ? 1.0 : -1.0
            normalized = sign * (abs(normalized) - deadZone) / (1.0 - deadZone)
        }

        // Apply sensitivity curve
        if sensitivity != 1.0 {
            let sign: Float = normalized > 0 ? 1.0 : -1.0
            normalized = sign * pow(abs(normalized), sensitivity)
        }

        // Invert if needed
        if invert {
            normalized = -normalized
        }

        return normalized
    }

    /// Normalize throttle to 0.0 to 1.0
    private func normalizeThrottle(
        value: Int,
        invert: Bool,
        deadZone: Float
    ) -> Float {
        // Convert to 0.0 to 1.0
        var normalized = Float(value) / 255.0

        // Invert if needed (T-Flight often has 0 = full throttle)
        if invert {
            normalized = 1.0 - normalized
        }

        // Apply dead zone at bottom
        if normalized < deadZone {
            normalized = 0.0
        } else {
            normalized = (normalized - deadZone) / (1.0 - deadZone)
        }

        return max(0.0, min(1.0, normalized))
    }

    /// Map T-Flight buttons to gamepad buttons
    private func mapButtons(_ tflightButtons: UInt32) -> UInt32 {
        var gamepadButtons: UInt32 = 0

        for (tflightIndex, gamepadButton) in configuration.buttonMappings {
            let tflightMask = UInt32(1 << (tflightIndex - 1))
            if (tflightButtons & tflightMask) != 0 {
                gamepadButtons |= gamepadButton.rawValue
            }
        }

        return gamepadButtons
    }

    /// Map hat switch position to D-pad buttons
    private func mapHatSwitch(_ hatValue: Int) -> UInt32 {
        // T-Flight hat switch values: 0=N, 1=NE, 2=E, 3=SE, 4=S, 5=SW, 6=W, 7=NW, 15=center
        switch hatValue {
        case 0: return GamepadButton.dpadUp.rawValue
        case 1: return GamepadButton.dpadUp.rawValue | GamepadButton.dpadRight.rawValue
        case 2: return GamepadButton.dpadRight.rawValue
        case 3: return GamepadButton.dpadDown.rawValue | GamepadButton.dpadRight.rawValue
        case 4: return GamepadButton.dpadDown.rawValue
        case 5: return GamepadButton.dpadDown.rawValue | GamepadButton.dpadLeft.rawValue
        case 6: return GamepadButton.dpadLeft.rawValue
        case 7: return GamepadButton.dpadUp.rawValue | GamepadButton.dpadLeft.rawValue
        default: return 0  // Center (15) or invalid
        }
    }
}
