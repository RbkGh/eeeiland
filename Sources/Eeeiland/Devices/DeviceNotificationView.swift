import AppKit
import SwiftUI
import EeeilandCore

/// Device symbol in the left wing, battery / name / status text in the right wing.
struct DeviceNotificationView: View {
    let kind: NotificationKind
    let notchWidth: CGFloat

    private var content: (device: BluetoothDevice, connected: Bool)? {
        switch kind {
        case let .deviceConnected(device): (device, true)
        case let .deviceDisconnected(device): (device, false)
        default: nil
        }
    }

    private static func symbol(for device: BluetoothDevice) -> String {
        let name = device.kind.symbolName
        if NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil { return name }
        return DeviceKind.other.symbolName
    }

    private static func text(for device: BluetoothDevice, connected: Bool) -> String {
        guard connected else { return "Disconnected" }
        if let battery = device.battery?.displayText { return battery }
        return device.kind == .other ? device.name : "Connected"
    }

    var body: some View {
        if let c = content {
            HStack(spacing: 0) {
                Image(systemName: Self.symbol(for: c.device))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(c.connected ? 1 : 0.5))
                    .frame(maxWidth: .infinity)
                Spacer().frame(width: notchWidth)
                Text(Self.text(for: c.device, connected: c.connected))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}
