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

    deinit { stop() }

    public func start() -> [BluetoothDevice] {
        stop()
        connectToken = IOBluetoothDevice.register(forConnectNotifications: self,
                                                  selector: #selector(deviceConnected(_:device:)))
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return paired.filter { $0.isConnected() }.map(snapshot)
    }

    public func stop() {
        connectToken?.unregister()
        connectToken = nil
        for token in disconnectTokens.values { token.unregister() }
        disconnectTokens.removeAll()
    }

    public func battery(address: String) -> DeviceBattery? {
        guard let device = IOBluetoothDevice(addressString: address) else { return nil }
        return Self.battery(of: device)
    }

    // MARK: - Callbacks (delivered on the main run loop)

    @objc private func deviceConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        if let address = device.addressString {
            disconnectTokens[address]?.unregister()
            disconnectTokens[address] = device.register(forDisconnectNotification: self,
                                                        selector: #selector(deviceDisconnected(_:device:)))
        }
        onConnect?(snapshot(device))
    }

    @objc private func deviceDisconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        if let address = device.addressString {
            disconnectTokens.removeValue(forKey: address)?.unregister()
        } else {
            note.unregister()
        }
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
