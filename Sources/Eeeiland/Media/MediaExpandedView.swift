import SwiftUI
import EeeilandCore

/// Expanded media panel: artwork, scrolling title/artist, scrubber and transport controls.
struct MediaExpandedView: View {
    let track: Track
    let media: MediaManager
    let notchHeight: CGFloat

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                ArtworkView(data: track.artwork, size: 60, cornerRadius: 10)
                VStack(alignment: .leading, spacing: 4) {
                    MarqueeText(text: track.title, font: .system(size: 14, weight: .semibold))
                    MarqueeText(text: track.artist, font: .system(size: 12), color: .white.opacity(0.65))
                }
            }
            if track.duration > 0 {
                Scrubber(track: track) { media.seek(to: $0) }
            }
            HStack(spacing: 36) {
                ControlButton(symbol: "backward.fill", size: 16) { media.send(.previousTrack) }
                ControlButton(symbol: track.isPlaying ? "pause.fill" : "play.fill", size: 22) {
                    media.send(.togglePlayPause)
                }
                ControlButton(symbol: "forward.fill", size: 16) { media.send(.nextTrack) }
            }
        }
        .padding(.top, notchHeight + 4)
        .padding(.horizontal, 28)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct ControlButton: View {
    let symbol: String
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Live progress bar; dragging previews the position and seeks on release.
private struct Scrubber: View {
    let track: Track
    let onSeek: (TimeInterval) -> Void
    @State private var dragProgress: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let progress = dragProgress ?? track.progress(at: context.date)
            HStack(spacing: 8) {
                timeLabel(progress * track.duration)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.25))
                        Capsule().fill(Color.white)
                            .frame(width: geo.size.width * min(max(progress, 0), 1))
                    }
                    .frame(height: dragProgress == nil ? 4 : 6)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            dragProgress = fraction(value.location.x, width: geo.size.width)
                        }
                        .onEnded { value in
                            let target = fraction(value.location.x, width: geo.size.width) * track.duration
                            dragProgress = nil
                            onSeek(target)
                        })
                }
                .frame(height: 14)
                timeLabel(track.duration)
            }
        }
    }

    private func fraction(_ x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        return Double(min(max(x / width, 0), 1))
    }

    private func timeLabel(_ seconds: TimeInterval) -> some View {
        let total = Int(max(0, seconds.isFinite ? seconds : 0))
        return Text(String(format: "%d:%02d", total / 60, total % 60))
            .font(.system(size: 10, weight: .medium).monospacedDigit())
            .foregroundStyle(.white.opacity(0.65))
            .frame(width: 34)
    }
}
