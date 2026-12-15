import AppKit
import SwiftUI
import EeeilandCore

/// Collapsed media content around the notch. `.compact`: artwork in the left wing and activity bars
/// in the right wing. `.peek`: artwork plus a scrolling "title · artist" line.
struct MediaCompactView: View {
    enum Style { case compact, peek }

    let track: Track
    let notchSize: CGSize
    let style: Style
    let waveform: WaveformManager
    var colorStyle: MediaColorStyle = .colored
    /// Shown instead of the activity bars (Focus replaces the waveform).
    var focusSymbol: String?

    var body: some View {
        HStack(spacing: 0) {
            ArtworkView(data: track.artwork, size: 20, cornerRadius: 6)
                .frame(maxWidth: .infinity)
            Spacer().frame(width: notchSize.width)
            Group {
                switch style {
                case .compact:
                    if let focusSymbol {
                        Image(systemName: focusSymbol)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(tint)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        LiveActivityBars(waveform: waveform, isPlaying: track.isPlaying, tint: tint)
                    }
                case .peek:
                    MarqueeText(text: [track.title, track.artist].filter { !$0.isEmpty }.joined(separator: " · "))
                        .padding(.horizontal, 10)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var tint: Color { MediaTint.color(for: track, style: colorStyle) }
}

/// Accent for bars and scrubber: artwork-derived when colored, white when mono.
@MainActor
enum MediaTint {
    static func color(for track: Track, style: MediaColorStyle) -> Color {
        guard style == .colored else { return .white }
        return track.artwork.flatMap(ArtworkColor.accent(of:)).map(Color.init(nsColor:)) ?? .white
    }
}

/// Square artwork with rounded corners; a music-note placeholder when there is none.
struct ArtworkView: View {
    let data: Data?
    let size: CGFloat
    let cornerRadius: CGFloat

    var body: some View {
        Group {
            if let data, let image = ArtworkImage.decoded(data) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.white.opacity(0.15)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Decoded artwork, cached by its data so views don't decode on every body evaluation.
@MainActor
enum ArtworkImage {
    private static var cache: (data: Data, image: NSImage?)?

    static func decoded(_ data: Data) -> NSImage? {
        if let cache, cache.data == data { return cache.image }
        let image = NSImage(data: data)
        cache = (data, image)
        return image
    }
}

/// Reads the waveform levels in its own body so 30 Hz level updates re-render only the bars.
struct LiveActivityBars: View {
    let waveform: WaveformManager
    let isPlaying: Bool
    let tint: Color

    var body: some View {
        ActivityBars(levels: waveform.levels, isPlaying: isPlaying, tint: tint)
    }
}

/// Four level bars. With `levels`, the bars follow the live waveform, stepping at the 30 Hz analysis
/// rate without implicit animation; without, they are simulated: animated at 30 fps while playing,
/// resting low while paused.
private struct ActivityBars: View {
    let levels: [Double]?
    let isPlaying: Bool
    let tint: Color

    private let barCount = 4
    private let maxHeight: CGFloat = 14
    private let minHeight: CGFloat = 3

    var body: some View {
        if let levels {
            bars { index in
                let level = index < levels.count ? levels[index] : 0
                return minHeight + (maxHeight - minHeight) * CGFloat(max(level, 0.15))
            }
        } else {
            // 30 fps is plenty for the simulated wave and halves the render cost of display-rate updates.
            TimelineView(.animation(minimumInterval: Durations.waveformFrame, paused: !isPlaying)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                bars { index in simulatedHeight(index: index, time: t) }
            }
        }
    }

    private func bars(height: @escaping (Int) -> CGFloat) -> some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(0..<barCount, id: \.self) { index in
                Capsule()
                    .fill(tint)
                    .frame(width: 3, height: height(index))
            }
        }
        .frame(height: maxHeight)
    }

    private func simulatedHeight(index: Int, time: TimeInterval) -> CGFloat {
        guard isPlaying else { return minHeight }
        let i = Double(index)
        let wave = (sin(time * (5 + i * 1.3) + i * 1.7) + sin(time * (3.1 + i * 0.7))) / 4 + 0.5
        return minHeight + (maxHeight - minHeight) * CGFloat(wave)
    }
}
