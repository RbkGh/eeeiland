import Foundation
import IOBluetooth
import CoreBluetooth
import EeeilandCore
import os

public protocol BluetoothMonitoring: AnyObject {
    var onConnect: ((BluetoothDevice) -> Void)? { get set }
    var onDisconnect: ((BluetoothDevice) -> Void)? { get set }
    /// Registers for notifications and returns the devices connected right now.
    func start() -> [BluetoothDevice]
    func stop()
    func battery(address: String) -> DeviceBattery?
}

public enum BluetoothAuthorization: Equatable {
    case allowed, denied, restricted, notDetermined

    public static func current() -> BluetoothAuthorization {
        switch CBManager.authorization {
        case .allowedAlways: return .allowed
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }
}

public final class BluetoothMonitor: NSObject, BluetoothMonitoring {
    public var onConnect: ((BluetoothDevice) -> Void)?
    public var onDisconnect: ((BluetoothDevice) -> Void)?

    private var connectToken: IOBluetoothUserNotification?
    private var disconnectTokens: [String: IOBluetoothUserNotification] = [:]
    private let log = Logger(subsystem: "com.eeeiland.app", category: "BluetoothMonitor")

    public override init() { super.init() }

    deinit { unregisterAll() }

    /// Must be called on the main thread: IOBluetooth delivers notifications on an IOBluetooth-owned thread; the callbacks below hop to main.
    public func start() -> [BluetoothDevice] {
        dispatchPrecondition(condition: .onQueue(.main))
        stop()
        connectToken = IOBluetoothDevice.register(forConnectNotifications: self,
                                                  selector: #selector(deviceConnected(_:device:)))
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        if connectToken == nil { log.error("Connect notification registration returned nil") }
        return paired.filter { $0.isConnected() && $0.addressString != nil }.map { device in
            trackDisconnect(device)
            return snapshot(device)
        }
    }

    /// Idempotent: replaces any existing disconnect token for the device's address.
    private func trackDisconnect(_ device: IOBluetoothDevice) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard let address = device.addressString else { return }
        disconnectTokens.removeValue(forKey: address)?.unregister()
        if let token = device.register(forDisconnectNotification: self,
                                       selector: #selector(deviceDisconnected(_:device:))) {
            disconnectTokens[address] = token
        } else {
            log.error("Disconnect registration returned nil for \(address, privacy: .public)")
        }
    }

    var trackedDisconnectCount: Int { disconnectTokens.count }

    public func stop() {
        dispatchPrecondition(condition: .onQueue(.main))
        unregisterAll()
    }

    private func unregisterAll() {
        connectToken?.unregister()
        connectToken = nil
        for token in disconnectTokens.values { token.unregister() }
        disconnectTokens.removeAll()
    }

    public func battery(address: String) -> DeviceBattery? {
        guard let device = IOBluetoothDevice(addressString: address) else { return nil }
        return Self.battery(of: device)
    }

    /// Paired devices connected right now, with battery levels. Does not register for notifications
    /// (used by the lock-screen widgets; independent of `start()`/`stop()`).
    public func connectedDevices() -> [BluetoothDevice] {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return paired.filter { $0.isConnected() && $0.addressString != nil }.map(snapshot)
    }

    // MARK: - Callbacks (IOBluetooth delivers off main; each hops to main first)

    @objc private func deviceConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.deviceConnected(note, device: device) }
            return
        }
        guard connectToken != nil, device.addressString != nil else { return }
        trackDisconnect(device)
        onConnect?(snapshot(device))
    }

    @objc private func deviceDisconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.deviceDisconnected(note, device: device) }
            return
        }
        guard connectToken != nil else { return } // stopped: tokens are already unregistered
        guard let address = device.addressString else { note.unregister(); return }
        disconnectTokens.removeValue(forKey: address)?.unregister()
        onDisconnect?(snapshot(device))
    }

    // MARK: - Snapshot

    private func snapshot(_ device: IOBluetoothDevice) -> BluetoothDevice {
        let name = device.name ?? "Bluetooth device"
        let kind = DeviceClassifier.kind(name: name,
                                         majorClass: UInt32(device.deviceClassMajor),
                                         minorClass: UInt32(device.deviceClassMinor),
                                         productID: Self.privateInt(device, "productID"))
        return BluetoothDevice(address: device.addressString ?? "", name: name, kind: kind,
                               battery: Self.battery(of: device))
    }

    /// Private KVC read, guarded so an unknown key can never raise an ObjC exception.
    private static func privateInt(_ object: NSObject, _ key: String) -> Int? {
        guard object.responds(to: NSSelectorFromString(key)) else { return nil }
        return object.value(forKey: key) as? Int
    }

    private static func percent(_ object: NSObject, _ key: String) -> Int? {
        guard let v = privateInt(object, key), v > 0 else { return nil }
        return v
    }

    private static func battery(of device: IOBluetoothDevice) -> DeviceBattery? {
        let b = DeviceBattery(left: percent(device, "batteryPercentLeft"),
                              right: percent(device, "batteryPercentRight"),
                              case: percent(device, "batteryPercentCase"),
                              single: percent(device, "batteryPercentSingle"))
        return b.isEmpty ? nil : b
    }
}
