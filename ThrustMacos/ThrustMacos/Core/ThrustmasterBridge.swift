//
//  ThrustmasterBridge.swift
//  ThrustMacos
//
//  Main controller that bridges T-Flight HOTAS to WheelerHost virtual gamepad
//

import Foundation
import Combine

/// Main bridge controller that connects all components
@MainActor
class ThrustmasterBridge: ObservableObject {

    // MARK: - Published Properties

    @Published private(set) var isRunning = false
    @Published private(set) var isTFlightConnected = false
    @Published private(set) var isWheelerConnected = false

    @Published private(set) var currentTFlightState = TFlightInputState()
    @Published private(set) var currentGamepadState = GamepadState()

    @Published var useMockMode = false {
        didSet {
            if isRunning {
                stop()
                start()
            }
        }
    }

    @Published var mappingConfiguration: MappingConfiguration = .default {
        didSet {
            inputMapper.configuration = mappingConfiguration
        }
    }

    // Statistics
    @Published private(set) var updateRate: Double = 0
    @Published private(set) var packetsSent: UInt64 = 0

    // MARK: - Private Properties

    private let hidReader = TFlightHIDReader()
    private var inputMapper: InputMapper!
    private var udpClient: WheelerUDPClient?

    // Rate limiting
    private var lastUpdateTime: Date?
    private var updateCount: Int = 0
    private var rateTimer: Timer?

    // MARK: - Initialization

    init() {
        inputMapper = InputMapper(configuration: .default)
        hidReader.delegate = self
    }

    // MARK: - Public Methods

    /// Start the bridge
    func start() {
        guard !isRunning else { return }

        print("🚀 Starting ThrustmasterBridge...")

        // Create UDP client (real or mock)
        if useMockMode {
            let mockClient = MockWheelerUDPClient()
            mockClient.logPackets = true
            udpClient = mockClient
        } else {
            udpClient = WheelerUDPClient()
        }

        // Set up UDP connection callback
        udpClient?.onConnectionStateChanged = { [weak self] connected in
            Task { @MainActor in
                self?.isWheelerConnected = connected
            }
        }

        // Connect to Wheeler daemon
        udpClient?.connect()

        // Start HID reader (real or mock)
        if useMockMode {
            hidReader.startMockMode()
        } else {
            hidReader.start()
        }

        // Start rate calculation timer
        startRateTimer()

        isRunning = true
        print("✅ ThrustmasterBridge started")
    }

    /// Stop the bridge
    func stop() {
        guard isRunning else { return }

        print("🛑 Stopping ThrustmasterBridge...")

        rateTimer?.invalidate()
        rateTimer = nil

        hidReader.stop()
        hidReader.stopMockMode()

        // Send neutral state before disconnecting
        udpClient?.sendNeutral()
        udpClient?.disconnect()
        udpClient = nil

        isRunning = false
        isTFlightConnected = false
        isWheelerConnected = false
        updateRate = 0

        print("✅ ThrustmasterBridge stopped")
    }

    /// Send current state manually (useful for testing)
    func sendCurrentState() {
        let report = XboxHIDReport.from(currentGamepadState)
        udpClient?.send(report: report)
    }

    // MARK: - Private Methods

    private func processInput(_ tflightState: TFlightInputState) {
        // Map T-Flight input to semantic gamepad state (for UI display)
        let gamepadState = inputMapper.map(tflightState)

        // Update published state
        currentTFlightState = tflightState
        currentGamepadState = gamepadState

        // Build raw 9-byte HID report and send to daemon
        let report = XboxHIDReport.from(gamepadState)
        udpClient?.send(report: report)

        // Update statistics
        updateCount += 1
        packetsSent = udpClient?.packetsSent ?? 0
    }

    private func calculateUpdateRate() {
        updateRate = Double(updateCount)
        updateCount = 0
    }

    private func startRateTimer() {
        rateTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            Task { @MainActor [weak self] in
                self?.calculateUpdateRate()
            }
        }
    }
}

// MARK: - TFlightHIDReaderDelegate

extension ThrustmasterBridge: TFlightHIDReaderDelegate {

    nonisolated func tflightDidConnect(_ reader: TFlightHIDReader) {
        Task { @MainActor in
            isTFlightConnected = true
            print("🎮 T-Flight connected to bridge")
        }
    }

    nonisolated func tflightDidDisconnect(_ reader: TFlightHIDReader) {
        Task { @MainActor in
            isTFlightConnected = false
            currentTFlightState = TFlightInputState()

            // Send neutral state when disconnected
            currentGamepadState = GamepadState()
            udpClient?.sendNeutral()

            print("🎮 T-Flight disconnected from bridge")
        }
    }

    nonisolated func tflightDidUpdateState(_ reader: TFlightHIDReader, state: TFlightInputState) {
        Task { @MainActor in
            processInput(state)
        }
    }
}

// MARK: - Preset Configurations

extension ThrustmasterBridge {

    func applyFlightSimPreset() {
        mappingConfiguration = .flightSim
        print("✈️ Applied Flight Simulator preset")
    }

    func applyRacingPreset() {
        mappingConfiguration = .racingGame
        print("🏎️ Applied Racing Game preset")
    }

    func applyDefaultPreset() {
        mappingConfiguration = .default
        print("🎮 Applied Default preset")
    }
}
