//
//  ContentView.swift
//  ThrustMacos
//
//  Main UI for the Thrustmaster to Virtual Gamepad bridge
//

import SwiftUI

struct ContentView: View {
    @StateObject private var bridge = ThrustmasterBridge()
    @StateObject private var dextInstaller = SystemExtensionInstaller()

    var body: some View {
        VStack(spacing: 20) {
            // Header
            headerSection

            Divider()

            // Status Section
            statusSection

            Divider()

            // Controller Visualization
            controllerVisualization

            Divider()

            // Raw Input Debug
            rawInputSection

            Divider()

            // Controls
            controlsSection

            Spacer()

            // Footer
            footerSection
        }
        .padding()
        .frame(minWidth: 500, minHeight: 600)
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "gamecontroller.fill")
                    .font(.largeTitle)
                    .foregroundColor(.accentColor)

                Text("ThrustMacos")
                    .font(.largeTitle)
                    .fontWeight(.bold)
            }

            Text("Thrustmaster T-Flight → Virtual Xbox Controller")
                .font(.subheadline)
                .foregroundColor(.secondary)

            Text("v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?").\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?")")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    // MARK: - Status Section

    private var statusSection: some View {
        HStack(spacing: 40) {
            // T-Flight Status
            statusIndicator(
                title: "T-Flight HOTAS",
                isConnected: bridge.isTFlightConnected,
                icon: "airplane"
            )

            // Arrow
            Image(systemName: "arrow.right")
                .font(.title2)
                .foregroundColor(.secondary)

            // Wheeler Status
            statusIndicator(
                title: "Virtual Gamepad",
                isConnected: bridge.isWheelerConnected,
                icon: "gamecontroller"
            )
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(12)
    }

    private func statusIndicator(title: String, isConnected: Bool, icon: String) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(isConnected ? Color.green.opacity(0.2) : Color.red.opacity(0.2))
                    .frame(width: 60, height: 60)

                Image(systemName: icon)
                    .font(.title)
                    .foregroundColor(isConnected ? .green : .red)
            }

            Text(title)
                .font(.caption)
                .fontWeight(.medium)

            Text(isConnected ? "Connected" : "Disconnected")
                .font(.caption2)
                .foregroundColor(isConnected ? .green : .red)
        }
    }

    // MARK: - Controller Visualization

    private var controllerVisualization: some View {
        VStack(spacing: 16) {
            Text("Input Preview")
                .font(.headline)

            HStack(spacing: 40) {
                // Left side - Joystick
                VStack(spacing: 8) {
                    Text("Joystick")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    StickVisualization(
                        x: CGFloat(bridge.currentGamepadState.leftStickX),
                        y: CGFloat(bridge.currentGamepadState.leftStickY)
                    )
                    .frame(width: 100, height: 100)

                    Text("X: \(bridge.currentGamepadState.leftStickX, specifier: "%.2f")")
                        .font(.caption2)
                        .monospacedDigit()
                    Text("Y: \(bridge.currentGamepadState.leftStickY, specifier: "%.2f")")
                        .font(.caption2)
                        .monospacedDigit()
                }

                // Center - Triggers (from twist)
                VStack(spacing: 8) {
                    Text("Triggers (Twist)")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    HStack(spacing: 4) {
                        // LT
                        VStack(spacing: 2) {
                            Text("LT")
                                .font(.system(size: 8))
                                .foregroundColor(.secondary)
                            ThrottleVisualization(value: CGFloat(bridge.currentGamepadState.brake))
                                .frame(width: 18, height: 80)
                        }
                        // RT
                        VStack(spacing: 2) {
                            Text("RT")
                                .font(.system(size: 8))
                                .foregroundColor(.secondary)
                            ThrottleVisualization(value: CGFloat(bridge.currentGamepadState.throttle))
                                .frame(width: 18, height: 80)
                        }
                    }

                    Text("LT: \(Int(bridge.currentGamepadState.brake * 100))%  RT: \(Int(bridge.currentGamepadState.throttle * 100))%")
                        .font(.caption2)
                        .monospacedDigit()
                }

                // Right side - Throttle lever (mapped to R-Stick X)
                VStack(spacing: 8) {
                    Text("Throttle (R-Stick)")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    StickVisualization(
                        x: CGFloat(bridge.currentGamepadState.rightStickX),
                        y: 0
                    )
                    .frame(width: 100, height: 100)

                    Text("X: \(bridge.currentGamepadState.rightStickX, specifier: "%.2f")")
                        .font(.caption2)
                        .monospacedDigit()
                }
            }

            // Buttons
            HStack(spacing: 8) {
                ForEach(0..<12, id: \.self) { index in
                    let isPressed = (bridge.currentGamepadState.buttons & (1 << index)) != 0
                    Circle()
                        .fill(isPressed ? Color.green : Color.gray.opacity(0.3))
                        .frame(width: 20, height: 20)
                        .overlay(
                            Text("\(index + 1)")
                                .font(.system(size: 8))
                                .foregroundColor(isPressed ? .white : .gray)
                        )
                }
            }
        }
        .padding()
        .background(Color.gray.opacity(0.05))
        .cornerRadius(12)
    }

    // MARK: - Raw Input Section

    @State private var showRawInput = false

    private var rawInputSection: some View {
        VStack(spacing: 8) {
            Button(action: { showRawInput.toggle() }) {
                HStack {
                    Text("Raw T-Flight Input")
                        .font(.headline)
                    Spacer()
                    Image(systemName: showRawInput ? "chevron.up" : "chevron.down")
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showRawInput {
                let raw = bridge.currentTFlightState

                VStack(alignment: .leading, spacing: 8) {
                    // Axes
                    Text("Axes").font(.caption).foregroundColor(.secondary)
                    HStack(spacing: 16) {
                        rawValueBox("X (Roll)", raw.joystickX)
                        rawValueBox("Y (Pitch)", raw.joystickY)
                        rawValueBox("Twist", raw.twist)
                        rawValueBox("Throttle", raw.throttle)
                        rawValueBox("Hat", raw.hatSwitch)
                    }

                    Divider()

                    // Buttons - show raw bitmask and individual buttons
                    Text("Buttons (raw: 0x\(String(raw.buttons, radix: 16, uppercase: true)))")
                        .font(.caption).foregroundColor(.secondary)

                    // Show buttons in rows of 8
                    let buttonCount = 16
                    VStack(spacing: 4) {
                        ForEach(0..<2, id: \.self) { row in
                            HStack(spacing: 6) {
                                ForEach(0..<8, id: \.self) { col in
                                    let idx = row * 8 + col
                                    if idx < buttonCount {
                                        let isPressed = (raw.buttons & UInt32(1 << idx)) != 0
                                        VStack(spacing: 1) {
                                            Text("B\(idx + 1)")
                                                .font(.system(size: 7))
                                                .foregroundColor(.secondary)
                                            RoundedRectangle(cornerRadius: 3)
                                                .fill(isPressed ? Color.green : Color.gray.opacity(0.2))
                                                .frame(width: 28, height: 18)
                                                .overlay(
                                                    Text(isPressed ? "ON" : "")
                                                        .font(.system(size: 7, weight: .bold))
                                                        .foregroundColor(.white)
                                                )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(8)
                .background(Color.gray.opacity(0.05))
                .cornerRadius(8)
            }
        }
        .padding(.horizontal)
    }

    private func rawValueBox(_ label: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 8))
                .foregroundColor(.secondary)
            Text("\(value)")
                .font(.system(size: 14, design: .monospaced))
                .fontWeight(.medium)
                .frame(minWidth: 40)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.gray.opacity(0.1))
                .cornerRadius(4)
        }
    }

    // MARK: - Controls Section

    private var controlsSection: some View {
        VStack(spacing: 16) {
            // Main control buttons
            HStack(spacing: 20) {
                Button(action: {
                    if bridge.isRunning {
                        bridge.stop()
                    } else {
                        bridge.start()
                    }
                }) {
                    Label(
                        bridge.isRunning ? "Stop Bridge" : "Start Bridge",
                        systemImage: bridge.isRunning ? "stop.fill" : "play.fill"
                    )
                    .frame(width: 140)
                }
                .buttonStyle(.borderedProminent)
                .tint(bridge.isRunning ? .red : .green)

                Toggle("Mock Mode", isOn: $bridge.useMockMode)
                    .toggleStyle(.switch)
                    .disabled(bridge.isRunning)
            }

            // Driver Extension
            HStack(spacing: 12) {
                Button(action: { dextInstaller.activate() }) {
                    Label("Install Virtual Gamepad", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(dextInstaller.isInstalling)

                Text(dextInstaller.status)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            // Preset buttons
            HStack(spacing: 12) {
                Text("Presets:")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Button("Default") { bridge.applyDefaultPreset() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                Button("Flight Sim") { bridge.applyFlightSimPreset() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                Button("Racing") { bridge.applyRacingPreset() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack {
            Text("Update Rate: \(Int(bridge.updateRate)) Hz")
                .font(.caption)
                .foregroundColor(.secondary)
                .monospacedDigit()

            Spacer()

            Text("Packets Sent: \(bridge.packetsSent)")
                .font(.caption)
                .foregroundColor(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal)
    }
}

// MARK: - Stick Visualization

struct StickVisualization: View {
    let x: CGFloat
    let y: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            let center = size / 2
            let radius = size / 2 - 10

            ZStack {
                // Background circle
                Circle()
                    .stroke(Color.gray.opacity(0.3), lineWidth: 2)

                // Crosshairs
                Path { path in
                    path.move(to: CGPoint(x: center, y: 5))
                    path.addLine(to: CGPoint(x: center, y: size - 5))
                    path.move(to: CGPoint(x: 5, y: center))
                    path.addLine(to: CGPoint(x: size - 5, y: center))
                }
                .stroke(Color.gray.opacity(0.2), lineWidth: 1)

                // Position indicator
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 16, height: 16)
                    .position(
                        x: center + x * radius,
                        y: center - y * radius  // Invert Y for natural up/down
                    )
            }
        }
    }
}

// MARK: - Throttle Visualization

struct ThrottleVisualization: View {
    let value: CGFloat

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                // Background
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.2))

                // Fill
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.green.opacity(0.8))
                    .frame(height: geometry.size.height * value)
            }
        }
    }
}

// Preview disabled for CLI builds
// #Preview { ContentView() }
