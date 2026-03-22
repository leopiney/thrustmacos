import Foundation
import Combine
import SystemExtensions

@MainActor
class SystemExtensionInstaller: NSObject, ObservableObject {
    static let dextBundleID = "com.leopiney.ThrustMacos.WheelerGamepadDriver"

    @Published var status: String = "Not installed"
    @Published var isInstalling = false

    func activate() {
        isInstalling = true

        // Log app location for debugging
        let bundlePath = Bundle.main.bundlePath
        let bundleID = Bundle.main.bundleIdentifier ?? "nil"
        print("=== SystemExtension Debug ===")
        print("App bundle path: \(bundlePath)")
        print("App bundle ID: \(bundleID)")
        print("Requesting dext: \(Self.dextBundleID)")

        // Check if .dext exists inside our bundle
        let dextPath = bundlePath + "/Contents/Library/SystemExtensions/WheelerGamepadDriver.dext"
        let dextExists = FileManager.default.fileExists(atPath: dextPath)
        print("Dext exists at expected path: \(dextExists)")
        if dextExists {
            if let dextInfo = NSDictionary(contentsOfFile: dextPath + "/Info.plist") {
                print("Dext bundle ID: \(dextInfo["CFBundleIdentifier"] ?? "nil")")
            }
        }

        // List SystemExtensions directory
        let sextDir = bundlePath + "/Contents/Library/SystemExtensions"
        if let contents = try? FileManager.default.contentsOfDirectory(atPath: sextDir) {
            print("SystemExtensions contents: \(contents)")
        } else {
            print("SystemExtensions directory NOT FOUND")
        }
        print("=============================")

        status = "Requesting activation from \(bundlePath)..."

        let request = OSSystemExtensionRequest.activationRequest(
            forExtensionWithIdentifier: Self.dextBundleID,
            queue: .main
        )
        request.delegate = self
        OSSystemExtensionManager.shared.submitRequest(request)
    }

    func deactivate() {
        isInstalling = true
        status = "Requesting deactivation..."

        let request = OSSystemExtensionRequest.deactivationRequest(
            forExtensionWithIdentifier: Self.dextBundleID,
            queue: .main
        )
        request.delegate = self
        OSSystemExtensionManager.shared.submitRequest(request)
    }
}

extension SystemExtensionInstaller: OSSystemExtensionRequestDelegate {
    nonisolated func request(_ request: OSSystemExtensionRequest,
                             actionForReplacingExtension existing: OSSystemExtensionProperties,
                             withExtension ext: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction {
        print("Replacing existing extension \(existing.bundleIdentifier)")
        return .replace
    }

    nonisolated func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        print("Extension needs user approval")
        Task { @MainActor in
            self.status = "Needs approval in System Settings > Privacy & Security"
            self.isInstalling = false
        }
    }

    nonisolated func request(_ request: OSSystemExtensionRequest,
                             didFinishWithResult result: OSSystemExtensionRequest.Result) {
        Task { @MainActor in
            switch result {
            case .completed:
                self.status = "Installed and active!"
                print("Extension activated successfully")
            case .willCompleteAfterReboot:
                self.status = "Will complete after reboot"
            @unknown default:
                self.status = "Unknown result"
            }
            self.isInstalling = false
        }
    }

    nonisolated func request(_ request: OSSystemExtensionRequest,
                             didFailWithError error: Error) {
        Task { @MainActor in
            self.status = "Error: \(error.localizedDescription)"
            self.isInstalling = false
            print("Extension error: \(error)")
        }
    }
}
