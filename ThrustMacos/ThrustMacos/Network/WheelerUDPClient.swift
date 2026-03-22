//
//  WheelerUDPClient.swift
//  ThrustMacos
//
//  Sends gamepad state to WheelerHost daemon via UDP
//

import Foundation
import Network

/// UDP client for communicating with WheelerHost daemon
class WheelerUDPClient {

    // MARK: - Properties

    private let host: NWEndpoint.Host
    private let port: NWEndpoint.Port
    private var connection: NWConnection?
    private let queue = DispatchQueue(label: "com.thrustmacos.udpclient")

    private(set) var isConnected = false
    private(set) var packetsSent: UInt64 = 0
    private(set) var lastError: Error?

    // Connection state callback
    var onConnectionStateChanged: ((Bool) -> Void)?

    // MARK: - Initialization

    init(host: String = "127.0.0.1", port: UInt16 = 12000) {
        self.host = NWEndpoint.Host(host)
        self.port = NWEndpoint.Port(rawValue: port)!
    }

    deinit {
        disconnect()
    }

    // MARK: - Connection Management

    /// Connect to the WheelerHost daemon
    func connect() {
        guard connection == nil else { return }

        let params = NWParameters.udp
        params.allowLocalEndpointReuse = true

        connection = NWConnection(host: host, port: port, using: params)

        connection?.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                print("✅ Connected to WheelerHost daemon at \(self?.host ?? ""):\(self?.port.rawValue ?? 0)")
                self?.isConnected = true
                DispatchQueue.main.async {
                    self?.onConnectionStateChanged?(true)
                }

            case .failed(let error):
                print("❌ UDP connection failed: \(error)")
                self?.lastError = error
                self?.isConnected = false
                DispatchQueue.main.async {
                    self?.onConnectionStateChanged?(false)
                }

            case .cancelled:
                print("🔌 UDP connection cancelled")
                self?.isConnected = false
                DispatchQueue.main.async {
                    self?.onConnectionStateChanged?(false)
                }

            case .waiting(let error):
                print("⏳ UDP connection waiting: \(error)")

            default:
                break
            }
        }

        connection?.start(queue: queue)
    }

    /// Disconnect from the daemon
    func disconnect() {
        connection?.cancel()
        connection = nil
        isConnected = false
        print("🔌 Disconnected from WheelerHost daemon")
    }

    // MARK: - Sending Data

    /// Send gamepad state to the WheelerHost daemon
    /// Uses the Wheeler UDP protocol format
    func send(state: GamepadState) {
        guard let connection = connection, isConnected else {
            return
        }

        // Pack data into Wheeler UDP protocol format
        // struct WheelerUDPPacket {
        //     float steerAngle;        // Steering angle in degrees
        //     float throttle;          // Throttle 0.0 to 1.0
        //     float brake;             // Brake 0.0 to 1.0
        //     uint32_t buttons;        // Button bitmask
        //     float leftStickX;        // Left stick X (-1.0 to 1.0)
        //     float leftStickY;        // Left stick Y (-1.0 to 1.0)
        //     float rightStickX;       // Right stick X (-1.0 to 1.0)
        //     float rightStickY;       // Right stick Y (-1.0 to 1.0)
        // };

        var packet = Data(capacity: 32)

        // Append floats and uint32 in little-endian format
        var steerAngle = state.steeringAngle
        var throttle = state.throttle
        var brake = state.brake
        var buttons = state.buttons
        var leftStickX = state.leftStickX
        var leftStickY = state.leftStickY
        var rightStickX = state.rightStickX
        var rightStickY = state.rightStickY

        packet.append(Data(bytes: &steerAngle, count: 4))
        packet.append(Data(bytes: &throttle, count: 4))
        packet.append(Data(bytes: &brake, count: 4))
        packet.append(Data(bytes: &buttons, count: 4))
        packet.append(Data(bytes: &leftStickX, count: 4))
        packet.append(Data(bytes: &leftStickY, count: 4))
        packet.append(Data(bytes: &rightStickX, count: 4))
        packet.append(Data(bytes: &rightStickY, count: 4))

        connection.send(content: packet, completion: .contentProcessed { [weak self] error in
            if let error = error {
                self?.lastError = error
                // Only log errors occasionally to avoid spam
                if self?.packetsSent ?? 0 % 1000 == 0 {
                    print("⚠️ UDP send error: \(error)")
                }
            } else {
                self?.packetsSent += 1
            }
        })
    }

    /// Send a neutral/reset state
    func sendNeutral() {
        send(state: GamepadState())
    }

    // MARK: - Status

    /// Get connection status string
    var statusDescription: String {
        if isConnected {
            return "Connected to \(host):\(port.rawValue) (Packets: \(packetsSent))"
        } else if let error = lastError {
            return "Error: \(error.localizedDescription)"
        } else {
            return "Disconnected"
        }
    }
}

// MARK: - Mock UDP Client for Testing

/// Mock UDP client that logs packets instead of sending them
class MockWheelerUDPClient: WheelerUDPClient {

    private(set) var lastSentState: GamepadState?
    var logPackets = false

    override func connect() {
        print("🎭 [Mock] Simulating connection to WheelerHost daemon")
        // Simulate immediate connection
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.onConnectionStateChanged?(true)
        }
    }

    override func disconnect() {
        print("🎭 [Mock] Simulating disconnection")
        onConnectionStateChanged?(false)
    }

    override func send(state: GamepadState) {
        lastSentState = state

        if logPackets {
            print("""
            🎭 [Mock] UDP Packet:
              Steering: \(String(format: "%.1f°", state.steeringAngle))
              Throttle: \(String(format: "%.0f%%", state.throttle * 100))
              Brake: \(String(format: "%.0f%%", state.brake * 100))
              L-Stick: (\(String(format: "%.2f", state.leftStickX)), \(String(format: "%.2f", state.leftStickY)))
              R-Stick: (\(String(format: "%.2f", state.rightStickX)), \(String(format: "%.2f", state.rightStickY)))
              Buttons: 0x\(String(state.buttons, radix: 16, uppercase: true))
            """)
        }
    }

    override var isConnected: Bool {
        return true
    }

    override var statusDescription: String {
        return "Mock Mode (No actual network connection)"
    }
}
