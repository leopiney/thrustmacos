//
//  WheelerUDPClient.swift
//  ThrustMacos
//
//  Sends raw 9-byte HID reports to WheelerHost daemon via UDP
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

    func connect() {
        guard connection == nil else { return }

        let params = NWParameters.udp
        params.allowLocalEndpointReuse = true

        connection = NWConnection(host: host, port: port, using: params)

        connection?.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                print("Connected to WheelerHost daemon at \(self?.host ?? ""):\(self?.port.rawValue ?? 0)")
                self?.isConnected = true
                DispatchQueue.main.async {
                    self?.onConnectionStateChanged?(true)
                }

            case .failed(let error):
                print("UDP connection failed: \(error)")
                self?.lastError = error
                self?.isConnected = false
                DispatchQueue.main.async {
                    self?.onConnectionStateChanged?(false)
                }

            case .cancelled:
                self?.isConnected = false
                DispatchQueue.main.async {
                    self?.onConnectionStateChanged?(false)
                }

            case .waiting(let error):
                print("UDP connection waiting: \(error)")

            default:
                break
            }
        }

        connection?.start(queue: queue)
    }

    func disconnect() {
        connection?.cancel()
        connection = nil
        isConnected = false
    }

    // MARK: - Sending Data

    /// Send a raw 9-byte HID report to the daemon
    func send(report: XboxHIDReport) {
        guard let connection = connection, isConnected else {
            return
        }

        let data = report.toData()

        connection.send(content: data, completion: .contentProcessed { [weak self] error in
            if let error = error {
                self?.lastError = error
                if self?.packetsSent ?? 0 % 1000 == 0 {
                    print("UDP send error: \(error)")
                }
            } else {
                self?.packetsSent += 1
            }
        })
    }

    /// Send a neutral/reset report (all centered, nothing pressed)
    func sendNeutral() {
        send(report: .neutral)
    }

    // MARK: - Status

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

class MockWheelerUDPClient: WheelerUDPClient {

    private(set) var lastSentReport: XboxHIDReport?
    var logPackets = false

    override func connect() {
        print("[Mock] Simulating connection to WheelerHost daemon")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.onConnectionStateChanged?(true)
        }
    }

    override func disconnect() {
        onConnectionStateChanged?(false)
    }

    override func send(report: XboxHIDReport) {
        lastSentReport = report

        if logPackets {
            print("""
            [Mock] HID Report: LSx=\(report.leftStickX) LSy=\(report.leftStickY) \
            LT=\(report.leftTrigger) RT=\(report.rightTrigger) \
            RSx=\(report.rightStickX) RSy=\(report.rightStickY) \
            btn=0x\(String(report.buttons, radix: 16)) hat=\(report.hatSwitch)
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
