import SwiftUI
import EeeilandCore

/// Glyph in the left wing, progress bar (and optional percentage) in the right wing, notch cut-out
/// in between. The volume glyph can show the default output device instead of the speaker.
struct HUDView: View {
    let kind: NotificationKind
    let notchWidth: CGFloat
    var style: HUDStyle = .white
    var showPercentage = false
    /// Default output device, used for the volume glyph when set.
    var outputKind: AudioOutputKind?

    private var isVolume: Bool {
        if case .volume = kind { return true }
        return false
    }

    private var glyph: String {
        switch kind {
        case let .volume(level, muted):
            if !muted, level > 0, let device = outputKind?.symbolName { return device }
            return HUDGlyph.volume(level: level, muted: muted)
        case let .brightness(level): return HUDGlyph.brightness(level: level)
        default: return ""
        }
    }

    private var fill: Double {
        switch kind {
        case let .volume(level, muted): muted ? 0 : level
        case let .brightness(level): level
        default: 0
        }
    }

    private var tint: Color {
        switch style {
        case .white: .white
        case .accent: .accentColor
        case .tinted: isVolume ? Color(red: 0.25, green: 0.6, blue: 1) : Color(red: 1, green: 0.8, blue: 0.2)
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: glyph)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(style == .tinted ? tint : .white)
                .contentTransition(.symbolEffect(.replace))
                .frame(maxWidth: .infinity)
            Spacer().frame(width: notchWidth)
            HStack(spacing: 8) {
                ProgressCapsule(fraction: fill, tint: tint)
                    .frame(width: showPercentage ? 58 : 80, height: 5)
                if showPercentage {
                    Text("\(Int((fill * 100).rounded()))%")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(value: fill))
                        .frame(width: 34, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: fill)
    }
}

private struct ProgressCapsule: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.22))
                Capsule().fill(tint)
                    .frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: fraction)
    }
}
