import SwiftUI
import EeeilandCore

/// Expanded media panel: flipping artwork with the source app's badge (tap opens the app),
/// scrolling title/artist with live bars, a tinted scrubber, transport controls flanked by the
/// optional shuffle/repeat and like/copy-link controls, and an artwork-tinted backdrop.
struct MediaExpandedView: View {
    let track: Track
    let media: MediaManager
    let waveform: WaveformManager
    let settings: EeeilandCore.Settings
    let notchHeight: CGFloat

    private var tint: Color { MediaTint.color(for: track, style: settings.mediaColorStyle) }
    private var appName: String { SourceApp.name(track.bundleID) ?? "App" }

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 14) {
                FlippingArtwork(track: track, size: 58, flips: settings.artworkFlip)
                    .overlay(alignment: .bottomTrailing) { SourceAppBadge(bundleID: track.bundleID) }
                    .onTapGesture { media.openSourceApp() }
                    .help(track.bundleID == nil ? "" : "Open \(appName)")
                VStack(alignment: .leading, spacing: 3) {
                    MarqueeText(text: track.title.isEmpty ? "Not Playing" : track.title,
                                font: .system(size: 15, weight: .semibold))
                    MarqueeText(text: track.artist, font: .system(size: 13, weight: .medium),
                                color: .white.opacity(0.6))
                }
                .id(track.identity)
                .transition(.opacity)
                LiveActivityBars(waveform: waveform, isPlaying: track.isPlaying, tint: tint)
                    .frame(width: 22)
            }
            Scrubber(track: track, tint: tint) { media.seek(to: $0) }
                .opacity(track.duration > 0 ? 1 : 0.35)
                .allowsHitTesting(track.duration > 0)
            controls
        }
        .padding(.top, notchHeight + 6)
        .padding(.horizontal, 26)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { backdrop }
        .animation(.easeInOut(duration: 0.35), value: track.identity)
        .contextMenu {
            Button("Copy Title") { media.copyTitle() }
            if track.bundleID != nil {
                Button("Open in \(appName)") { media.openSourceApp() }
            }
            if media.extras?.supportsCopyLink == true {
                Button("Copy Link") { media.copyLink() }
            }
        }
    }

    @ViewBuilder
    private var backdrop: some View {
        if settings.mediaColorStyle == .colored, track.artwork != nil {
            LinearGradient(colors: [tint.opacity(0.30), tint.opacity(0.10), .clear],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .animation(.easeInOut(duration: 0.6), value: track.identity)
        }
    }

    private var controls: some View {
        let extras = settings.showExtraControls ? media.extras : nil
        return HStack(spacing: 0) {
            if settings.showExtraControls {
                HStack(spacing: 6) {
                    ExtraButton(symbol: "shuffle", isOn: extras?.shuffle == true, enabled: extras?.supportsShuffle == true,
                                tint: tint, help: "Shuffle") { media.toggleShuffle() }
                    ExtraButton(symbol: extras?.repeatMode == .one ? "repeat.1" : "repeat",
                                isOn: (extras?.repeatMode ?? .off) != .off, enabled: extras?.supportsRepeat == true,
                                tint: tint, help: "Repeat") { media.cycleRepeat() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 26) {
                ControlButton(symbol: "backward.fill", size: 17) { media.send(.previousTrack) }
                ControlButton(symbol: track.isPlaying ? "pause.fill" : "play.fill", size: 24) {
                    media.send(.togglePlayPause)
                }
                ControlButton(symbol: "forward.fill", size: 17) { media.send(.nextTrack) }
            }
            if settings.showExtraControls {
                HStack(spacing: 6) {
                    ExtraButton(symbol: extras?.liked == true ? "star.fill" : "star", isOn: extras?.liked == true,
                                enabled: extras?.supportsLike == true, tint: tint, help: "Favorite") { media.toggleLike() }
                    CopyLinkButton(enabled: extras?.supportsCopyLink == true, tint: tint) { media.copyLink() }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .frame(height: 30)
    }
}

// MARK: - Artwork

/// Artwork that flips around its vertical axis when the track changes: the old cover turns away,
/// the new one turns in (180° in total). Artwork that arrives mid-flip is picked up at the swap.
private struct FlippingArtwork: View {
    let track: Track
    let size: CGFloat
    let flips: Bool

    @State private var shown: Data?
    @State private var pending: Data?
    @State private var angle: Double = 0
    @State private var isFlipping = false

    var body: some View {
        ArtworkView(data: shown, size: size, cornerRadius: 12)
            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
            .onAppear { shown = track.artwork }
            .onChange(of: track.identity) { _, _ in flip() }
            .onChange(of: track.artwork) { _, artwork in
                if isFlipping { pending = artwork } else { shown = artwork }
            }
    }

    private func flip() {
        guard flips else {
            shown = track.artwork
            return
        }
        pending = track.artwork
        guard !isFlipping else { return }
        isFlipping = true
        withAnimation(.easeIn(duration: 0.16)) { angle = 90 } completion: {
            shown = pending
            angle = -90
            withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) { angle = 0 } completion: {
                isFlipping = false
            }
        }
    }
}

/// The player app's icon on the artwork's corner.
private struct SourceAppBadge: View {
    let bundleID: String?

    var body: some View {
        if let icon = SourceApp.icon(bundleID) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 20, height: 20)
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                .offset(x: 6, y: 6)
        }
    }
}

// MARK: - Controls

private struct ControlButton: View {
    let symbol: String
    let size: CGFloat
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 36, height: 30)
                .background(Circle().fill(Color.white.opacity(isHovering ? 0.12 : 0)).frame(width: 34, height: 34))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }
}

/// Small toggle (shuffle, repeat, favorite): tinted when on, dim when off, faint when unsupported.
private struct ExtraButton: View {
    let symbol: String
    let isOn: Bool
    let enabled: Bool
    let tint: Color
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isOn ? tint : Color.white.opacity(0.6))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 26, height: 24)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(isOn ? 0.12 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
        .help(help)
        .animation(.easeOut(duration: 0.15), value: isOn)
    }
}

private struct CopyLinkButton: View {
    let enabled: Bool
    let tint: Color
    let action: () -> Void
    @State private var copied = false

    var body: some View {
        Button {
            action()
            copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { copied = false }
        } label: {
            Image(systemName: copied ? "checkmark" : "link")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(copied ? tint : Color.white.opacity(0.6))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
        .help("Copy Link")
    }
}

private struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Scrubber

/// Live progress bar; dragging previews the position and seeks on release.
private struct Scrubber: View {
    let track: Track
    let tint: Color
    let onSeek: (TimeInterval) -> Void
    @State private var dragProgress: Double?
    @State private var isHovering = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let progress = dragProgress ?? track.progress(at: context.date)
            let thick = dragProgress != nil || isHovering
            HStack(spacing: 8) {
                timeLabel(progress * track.duration)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.2))
                        Capsule().fill(tint)
                            .frame(width: geo.size.width * min(max(progress, 0), 1))
                    }
                    .frame(height: thick ? 7 : 5)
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
                .onHover { isHovering = $0 }
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: thick)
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
            .foregroundStyle(.white.opacity(0.6))
            .frame(width: 34)
    }
}
