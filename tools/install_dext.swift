import Foundation
import SystemExtensions

class ExtensionInstaller: NSObject, OSSystemExtensionRequestDelegate {
    let semaphore = DispatchSemaphore(value: 0)
    var result: Bool = false

    func install() {
        let bundleID = "com.thrustmacos.WheelerGamepadDriver"
        print("Requesting activation of: \(bundleID)")

        let request = OSSystemExtensionRequest.activationRequest(
            forExtensionWithIdentifier: bundleID,
            queue: .main
        )
        request.delegate = self
        OSSystemExtensionManager.shared.submitRequest(request)

        // Wait for result
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 30))
    }

    func request(_ request: OSSystemExtensionRequest, actionForReplacingExtension existing: OSSystemExtensionProperties, withExtension ext: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction {
        print("Replacing existing extension...")
        return .replace
    }

    func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        print("User approval needed. Check System Settings > Privacy & Security.")
    }

    func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) {
        switch result {
        case .completed:
            print("Extension activated successfully!")
            self.result = true
        case .willCompleteAfterReboot:
            print("Extension will complete after reboot.")
            self.result = true
        @unknown default:
            print("Unknown result: \(result)")
        }
        semaphore.signal()
    }

    func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) {
        print("ERROR: \(error.localizedDescription)")
        print("Details: \(error)")
        semaphore.signal()
    }
}

let installer = ExtensionInstaller()
installer.install()
