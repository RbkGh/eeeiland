import Foundation

/// Low-battery warning for connected Bluetooth audio devices. Fires once when the lowest of the
/// left, right or single battery drops below `threshold`; re-arms once it is back at `rearm` or
/// more, or after the device reconnects. The case battery is ignored.
public struct DeviceBatteryWarning: Sendable {
    public static let threshold = 20
    public static let rearm = 25

    private var fired: Set<String> = []

    public init() {}

    /// Lowest level that counts for the warning.
    public static func lowest(_ battery: DeviceBattery?) -> Int? {
        guard let battery else { return nil }
        return [battery.left, battery.right, battery.single].compactMap { $0 }.min()
    }

    /// Feeds a fresh reading of a connected device; returns the notification to show, if any.
    public mutating func update(_ device: BluetoothDevice) -> NotificationKind? {
        guard let level = Self.lowest(device.battery) else { return nil }
        if level >= Self.rearm {
            fired.remove(device.address)
            return nil
        }
        guard level < Self.threshold, !fired.contains(device.address) else { return nil }
        fired.insert(device.address)
        return .deviceLowBattery(device)
    }

    /// Connecting or disconnecting re-arms the warning for the device.
    public mutating func reset(address: String) {
        fired.remove(address)
    }
}
