import AppKit
import SwiftUI
import EeeilandCore

/// Device symbol in the left wing (springs in with a bounce); in the right wing a battery ring per
/// bud for AirPods-style devices, otherwise battery / name / status text. Low battery shows a red
/// battery glyph with the lowest level.
struct DeviceNotificationView: View {
    enum Mode { case connected, disconnected, lowBattery }

    let kind: NotificationKind
    let notchWidth: CGFloat

    private var content: (device: BluetoothDevice, mode: Mode)? {
        switch kind {
        case let .deviceConnected(device): (device, .connected)
        case let .deviceDisconnected(device): (device, .disconnected)
        case let .deviceLowBattery(device): (device, .lowBattery)
        default: nil
        }
    }

    static func symbol(for device: BluetoothDevice) -> String {
        let name = device.kind.symbolName
        if NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil { return name }
        return DeviceKind.other.symbolName
    }

    private static func text(for device: BluetoothDevice, mode: Mode) -> String {
        switch mode {
        case .disconnected: return "Disconnected"
        case .lowBattery: return DeviceBatteryWarning.lowest(device.battery).map { "\($0)%" } ?? "Low Battery"
        case .connected:
            if let battery = device.battery?.displayText { return battery }
            return device.kind == .other ? device.name : "Connected"
        }
    }

    var body: some View {
        if let c = content {
            HStack(spacing: 0) {
                AppearingSymbol(name: Self.symbol(for: c.device), dimmed: c.mode == .disconnected)
                    .frame(maxWidth: .infinity)
                Spacer().frame(width: notchWidth)
                rightWing(c.device, mode: c.mode)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func rightWing(_ device: BluetoothDevice, mode: Mode) -> some View {
        if mode == .connected, let battery = device.battery, let left = battery.left, let right = battery.right {
            HStack(spacing: 8) {
                BudRing(label: "L", level: left)
                BudRing(label: "R", level: right)
            }
        } else if mode == .lowBattery {
            HStack(spacing: 5) {
                Image(systemName: "battery.25percent")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.red)
                    .symbolEffect(.pulse, options: .repeating)
                Text(Self.text(for: device, mode: mode))
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.red)
            }
        } else {
            Text(Self.text(for: device, mode: mode))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}

/// Device symbol that scales in and bounces once when it appears.
private struct AppearingSymbol: View {
    let name: String
    let dimmed: Bool
    @State private var appeared = false

    var body: some View {
        Image(systemName: name)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white.opacity(dimmed ? 0.5 : 1))
            .symbolEffect(.bounce, value: appeared)
            .scaleEffect(appeared ? 1 : 0.5)
            .opacity(appeared ? 1 : 0)
            .onAppear {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6).delay(0.1)) { appeared = true }
            }
    }
}

/// Small circular battery gauge for one earbud, with its percentage beside it.
private struct BudRing: View {
    let label: String
    let level: Int
    @State private var shown: Double = 0

    private var color: Color { level < DeviceBatteryWarning.threshold ? .red : .green }

    var body: some View {
        HStack(spacing: 3) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.2), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: shown)
                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(label)
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .frame(width: 16, height: 16)
            Text("\(level)%")
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.6).delay(0.15)) { shown = Double(min(max(level, 0), 100)) / 100 }
        }
    }
}
