import Foundation
import ApplicationServices
import CoreBluetooth
import os

/// Accessibility trust (needed by the media-key event tap).
public enum AccessibilityPermission {
    public static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system "would like to control this computer" prompt when not yet trusted, and returns the
    /// current state. The prompt only appears once per launch; callers also open the privacy pane.
    @discardableResult
    public static func prompt() -> Bool {
        // kAXTrustedCheckOptionPrompt's value; spelled out to avoid touching the mutable global.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }
}

/// Triggers the Bluetooth consent prompt by creating a `CBCentralManager` (the prompt appears the first time
/// any Core Bluetooth manager is created while the state is not determined). Keeps the manager alive so the
/// prompt stays up; never scans.
public final class BluetoothPermission: NSObject, CBCentralManagerDelegate {
    public static let shared = BluetoothPermission()

    private var manager: CBCentralManager?
    private let log = Logger(subsystem: "com.eeeiland.app", category: "BluetoothPermission")

    private override init() { super.init() }

    public func request() {
        guard manager == nil else { return }
        log.info("Requesting Bluetooth authorization")
        manager = CBCentralManager(delegate: self, queue: nil, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }

    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        log.info("Bluetooth authorization now \(String(describing: BluetoothAuthorization.current()), privacy: .public)")
    }
}

/// Whether the Focus database (`~/Library/DoNotDisturb/DB`) can be read, i.e. Full Disk Access was granted.
/// Without it Focus changes are still detected live, but the Focus active at launch is unknown.
public enum FocusDatabaseProbe {
    public static var isReadable: Bool {
        let path = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/DoNotDisturb/DB/Assertions.json").path
        guard let handle = FileHandle(forReadingAtPath: path) else { return false }
        try? handle.close()
        return true
    }
}
