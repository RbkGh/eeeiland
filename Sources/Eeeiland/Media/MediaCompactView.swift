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

    var body: some View {
        HStack(spacing: 0) {
            ArtworkView(data: track.artwork, size: 20, cornerRadius: 6)
                .frame(maxWidth: .infinity)
            Spacer().frame(width: notchSize.width)
            Group {
                switch style {
                case .compact:
                    ActivityBars(isPlaying: track.isPlaying, tint: tint)
                case .peek:
                    MarqueeText(text: [track.title, track.artist].filter { !$0.isEmpty }.joined(separator: " · "))
                        .padding(.horizontal, 10)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var tint: Color {
        track.artwork.flatMap(ArtworkColor.average(of:)).map(Color.init(nsColor:)) ?? .white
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

/// Four simulated level bars; animated while playing, resting low while paused.
private struct ActivityBars: View {
    let isPlaying: Bool
    let tint: Color

    private let barCount = 4
    private let maxHeight: CGFloat = 14
    private let minHeight: CGFloat = 3

    var body: some View {
        TimelineView(.animation(paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<barCount, id: \.self) { index in
                    Capsule()
                        .fill(tint)
                        .frame(width: 3, height: height(index: index, time: t))
                }
            }
            .frame(height: maxHeight)
        }
    }

    private func height(index: Int, time: TimeInterval) -> CGFloat {
        guard isPlaying else { return minHeight }
        let i = Double(index)
        let wave = (sin(time * (5 + i * 1.3) + i * 1.7) + sin(time * (3.1 + i * 0.7))) / 4 + 0.5
        return minHeight + (maxHeight - minHeight) * CGFloat(wave)
    }
}
