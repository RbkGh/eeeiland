import SwiftUI
import EeeilandCore

/// Battery glyph in the left wing, title and optional percentage in the right wing.
struct BatteryNotificationView: View {
    let kind: NotificationKind
    let notchWidth: CGFloat
    var showPercentage = true

    private var content: (level: Double, color: Color, title: String, charging: Bool, showsLevel: Bool) {
        switch kind {
        case let .charging(level): (level, .green, "Charging", true, true)
        case let .lowBattery(level): (level, .red, "Low Battery", false, true)
        case .lowPowerMode: (BatteryLevelCache.lastLevel ?? 0.5, .yellow, "Low Power Mode", false, false)
        default: (0, .white, "", false, false)
        }
    }

    var body: some View {
        let c = content
        HStack(spacing: 0) {
            BatteryGlyph(level: c.level, color: c.color, charging: c.charging)
                .frame(maxWidth: .infinity)
            Spacer().frame(width: notchWidth)
            VStack(alignment: .leading, spacing: 0) {
                Text(c.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                if showPercentage, c.showsLevel {
                    Text("\(Int((c.level * 100).rounded()))%")
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(c.color.opacity(0.9))
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
        }
    }
}

/// Last known level for the Low Power Mode glyph (the notification carries none).
@MainActor
enum BatteryLevelCache {
    static var lastLevel: Double?
}

/// Drawn battery: rounded body whose fill matches the level, a terminal nub, and a bolt that
/// pulses while charging. The fill grows in when it appears.
struct BatteryGlyph: View {
    let level: Double
    let color: Color
    let charging: Bool
    @State private var shownLevel: Double = 0
    @State private var boltPulse = false

    private let bodySize = CGSize(width: 26, height: 13)

    var body: some View {
        HStack(spacing: 1.5) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .stroke(Color.white.opacity(0.45), lineWidth: 1.2)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(color)
                    .frame(width: max(2, (bodySize.width - 4) * shownLevel))
                    .padding(2)
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 9, weight: .black))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.6), radius: 1)
                        .scaleEffect(boltPulse ? 1.15 : 0.9)
                        .opacity(boltPulse ? 1 : 0.75)
                        .frame(width: bodySize.width)
                }
            }
            .frame(width: bodySize.width, height: bodySize.height)
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(Color.white.opacity(0.45))
                .frame(width: 2, height: 5)
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.85).delay(0.1)) {
                shownLevel = min(max(level, 0), 1)
            }
            if charging {
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { boltPulse = true }
            }
        }
        .onChange(of: level) { _, new in
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { shownLevel = min(max(new, 0), 1) }
        }
    }
}
