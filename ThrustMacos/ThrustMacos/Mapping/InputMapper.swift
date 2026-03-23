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
    static let dpadUp       = GamepadButton(rawValue: 0x0400)
    static let dpadDown     = GamepadButton(rawValue: 0x0800)
    static let dpadLeft     = GamepadButton(rawValue: 0x1000)
    static let dpadRight    = GamepadButton(rawValue: 0x2000)
}

/// Standard gamepad state (matching Wheeler UDP protocol)
struct GamepadState: Equatable {
    // Wheeler-specific inputs for racing/flight
    var steeringAngle: Float = 0.0     // -900 to 900 degrees
    var throttle: Float = 0.0          // 0.0 to 1.0
    var brake: Float = 0.0             // 0.0 to 1.0

    // Standard gamepad buttons
    var buttons: UInt32 = 0

    // Analog sticks (-1.0 to 1.0)
    var leftStickX: Float = 0.0
    var leftStickY: Float = 0.0
    var rightStickX: Float = 0.0
    var rightStickY: Float = 0.0

    // Helper to check button state
    func isPressed(_ button: GamepadButton) -> Bool {
        return (buttons & button.rawValue) != 0
    }

    // Helper to set button state
    mutating func setButton(_ button: GamepadButton, pressed: Bool) {
        if pressed {
            buttons |= button.rawValue
        } else {
            buttons &= ~button.rawValue
        }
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
        1: .leftBumper,     // L1
        2: .rightBumper,    // R1
        3: .dpadDown,       // Arrow Down
        4: .dpadUp,         // Arrow Up
        5: .dpadLeft,       // Arrow Left
        6: .dpadRight,      // Arrow Right
        7: .back,           // Select
        8: .start,          // Start
        9: .leftStick,      // L3
        10: .rightStick,    // R3
        11: .leftBumper,    // Additional L
        12: .rightBumper    // Additional R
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
            output.brake = yawNormalized       // L2 (leftTrigger in daemon)
            output.throttle = 0.0
        } else if yawNormalized < 0 {
            output.throttle = -yawNormalized   // R2 (rightTrigger in daemon)
            output.brake = 0.0
        } else {
            output.brake = 0.0
            output.throttle = 0.0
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
        // Hat switch values: 0=center, 1=N, 2=NE, 3=E, 4=SE, 5=S, 6=SW, 7=W, 8=NW
        switch hatValue {
        case 1: return GamepadButton.dpadUp.rawValue
        case 2: return GamepadButton.dpadUp.rawValue | GamepadButton.dpadRight.rawValue
        case 3: return GamepadButton.dpadRight.rawValue
        case 4: return GamepadButton.dpadDown.rawValue | GamepadButton.dpadRight.rawValue
        case 5: return GamepadButton.dpadDown.rawValue
        case 6: return GamepadButton.dpadDown.rawValue | GamepadButton.dpadLeft.rawValue
        case 7: return GamepadButton.dpadLeft.rawValue
        case 8: return GamepadButton.dpadUp.rawValue | GamepadButton.dpadLeft.rawValue
        default: return 0  // Center or invalid
        }
    }
}
