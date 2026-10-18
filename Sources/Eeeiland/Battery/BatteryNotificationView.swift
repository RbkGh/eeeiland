import SwiftUI
import EeeilandCore

/// Icon in the left wing, text in the right wing, notch cut-out in between.
struct BatteryNotificationView: View {
    let kind: NotificationKind
    let notchWidth: CGFloat

    private var content: (symbol: String, color: Color, title: String, detail: String?) {
        switch kind {
        case let .charging(level):
            ("battery.100percent.bolt", .green, "Charging", Self.percent(level))
        case let .lowBattery(level):
            ("battery.25percent", .red, "Low Battery", Self.percent(level))
        case .lowPowerMode:
            ("battery.75percent", .yellow, "Low Power Mode", nil)
        default:
            ("", .white, "", nil)
        }
    }

    private static func percent(_ level: Double) -> String {
        "\(Int((level * 100).rounded()))%"
    }

    var body: some View {
        let c = content
        HStack(spacing: 0) {
            Image(systemName: c.symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(c.color)
                .frame(maxWidth: .infinity)
            Spacer().frame(width: notchWidth)
            VStack(spacing: 0) {
                Text(c.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                if let detail = c.detail {
                    Text(detail)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
        }
    }
}
