import SwiftUI
import EeeilandCore

/// Glyph in the left wing, progress bar in the right wing, notch cut-out in between.
struct HUDView: View {
    let kind: NotificationKind
    let notchWidth: CGFloat

    private var glyph: String {
        switch kind {
        case let .volume(level, muted): HUDGlyph.volume(level: level, muted: muted)
        case let .brightness(level): HUDGlyph.brightness(level: level)
        default: ""
        }
    }

    private var fill: Double {
        switch kind {
        case let .volume(level, muted): muted ? 0 : level
        case let .brightness(level): level
        default: 0
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: glyph)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
            Spacer().frame(width: notchWidth)
            ProgressCapsule(fraction: fill)
                .frame(width: 80, height: 4)
                .frame(maxWidth: .infinity)
        }
    }
}

private struct ProgressCapsule: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.25))
                Capsule().fill(Color.white)
                    .frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: fraction)
    }
}
