import SwiftUI

/// The animated picture at the top of each onboarding page: a slice of desktop with a notch acting out the
/// feature the page is about.
struct OnboardingIllustration: View {
    let page: OnboardingPage

    var body: some View {
        switch page {
        case .welcome, .done: MorphDemo(celebrate: page == .done)
        case .accessibility: VolumeDemo()
        case .media: MediaDemo()
        case .bluetooth:
            PulseDemo(width: 290) {
                Image(systemName: "airpodspro").font(.system(size: 15, weight: .medium))
            } trailing: {
                Text("L 80%  R 75%").font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.green)
            }
        case .calendar:
            PulseDemo(width: 320) {
                HStack(spacing: 6) {
                    Circle().fill(.orange).frame(width: 7, height: 7)
                    Text("Design review").font(.system(size: 11, weight: .semibold))
                }
            } trailing: {
                Text("in 8 min").font(.system(size: 11, weight: .medium)).foregroundStyle(.orange)
            }
        case .location: WeatherDemo()
        }
    }
}

// MARK: Stage

/// Wallpaper, a menu bar strip and a black notch of the given size, centered at the top.
private struct NotchStage<Content: View>: View {
    var width: CGFloat
    var height: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.16, green: 0.20, blue: 0.42), Color(red: 0.45, green: 0.27, blue: 0.55),
                                    Color(red: 0.93, green: 0.55, blue: 0.45)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Rectangle().fill(.black.opacity(0.18)).frame(height: 28)
            HStack(spacing: 16) {
                Image(systemName: "apple.logo")
                Text("Finder").fontWeight(.semibold)
                Text("File")
                Text("Edit")
                Spacer()
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Text("9:41")
            }
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 16)
            .frame(height: 28)

            ZStack(alignment: .top) {
                NotchShape(width: width, height: height, bottomRadius: height > 40 ? 26 : 12, topRadius: 8)
                    .fill(.black)
                    .shadow(color: .black.opacity(height > 40 ? 0.4 : 0), radius: 16, y: 6)
                content
                    .foregroundStyle(.white)
                    .frame(width: max(0, width - 36), height: height)
            }
            .frame(width: width, height: height)
        }
    }
}

// MARK: Welcome: idle → compact → expanded

private struct MorphDemo: View {
    let celebrate: Bool
    @State private var phase = 0

    private var size: CGSize {
        switch phase {
        case 1: CGSize(width: 300, height: 30)
        case 2: CGSize(width: 420, height: 150)
        default: CGSize(width: 180, height: 30)
        }
    }

    var body: some View {
        NotchStage(width: size.width, height: size.height) {
            ZStack {
                if phase == 1 {
                    HStack {
                        Artwork(size: 18)
                        Spacer()
                        Bars(height: 14)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
                } else if phase == 2 {
                    ExpandedPlayer()
                        .padding(.top, 34)
                        .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .top)))
                }
                if celebrate && phase == 0 {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.green)
                        .transition(.opacity)
                }
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(phase == 2 ? 2.4 : 1.6))
                withAnimation(.spring(response: 0.5, dampingFraction: 0.78)) { phase = (phase + 1) % 3 }
            }
        }
    }
}

private struct ExpandedPlayer: View {
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Artwork(size: 50)
                VStack(alignment: .leading, spacing: 5) {
                    RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.9)).frame(width: 140, height: 9)
                    RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.45)).frame(width: 90, height: 8)
                }
                Spacer()
                Bars(height: 20)
            }
            Capsule().fill(.white.opacity(0.2)).frame(height: 4)
                .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: 130, height: 4) }
            HStack(spacing: 30) {
                Image(systemName: "backward.fill")
                Image(systemName: "pause.fill").font(.system(size: 18))
                Image(systemName: "forward.fill")
            }
            .font(.system(size: 14))
        }
        .padding(.horizontal, 10)
    }
}

private struct Artwork: View {
    let size: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
            .fill(LinearGradient(colors: [.pink, .orange], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .overlay { Image(systemName: "music.note").font(.system(size: size * 0.5)).foregroundStyle(.white.opacity(0.9)) }
    }
}

/// Four bars bouncing like the live waveform.
private struct Bars: View {
    let height: CGFloat
    var color: Color = .orange

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    let v = 0.35 + 0.65 * abs(sin(t * (2.6 + Double(i) * 0.9) + Double(i)))
                    Capsule().fill(color).frame(width: 3, height: max(3, height * v))
                }
            }
            .frame(height: height)
        }
    }
}

// MARK: Accessibility: fake volume HUD

private struct VolumeDemo: View {
    @State private var level = 0.3
    @State private var pressed: Int? = nil   // 0 = down, 1 = up

    var body: some View {
        ZStack(alignment: .bottom) {
            NotchStage(width: 320, height: 30) {
                HStack {
                    Image(systemName: level < 0.34 ? "speaker.wave.1.fill" : level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                    Spacer()
                    Capsule().fill(.white.opacity(0.2)).frame(width: 90, height: 5)
                        .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: 90 * level, height: 5) }
                }
            }
            HStack(spacing: 10) {
                Keycap(symbol: "speaker.wave.1.fill", label: "F11", isPressed: pressed == 0)
                Keycap(symbol: "speaker.wave.3.fill", label: "F12", isPressed: pressed == 1)
            }
            .padding(.bottom, 28)
        }
        .task {
            var goingUp = true
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(0.45))
                if level >= 0.95 { goingUp = false } else if level <= 0.15 { goingUp = true }
                withAnimation(.spring(duration: 0.25)) {
                    pressed = goingUp ? 1 : 0
                    level = min(1, max(0.0625, level + (goingUp ? 0.125 : -0.125)))
                }
                try? await Task.sleep(for: .seconds(0.12))
                withAnimation(.easeOut(duration: 0.15)) { pressed = nil }
            }
        }
    }
}

private struct Keycap: View {
    let symbol: String
    let label: String
    let isPressed: Bool

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).font(.system(size: 12))
            Text(label).font(.system(size: 8, weight: .medium)).foregroundStyle(.secondary)
        }
        .frame(width: 46, height: 38)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.background.secondary)
            .shadow(color: .black.opacity(isPressed ? 0.05 : 0.25), radius: isPressed ? 0 : 1, y: isPressed ? 0 : 1.5))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.separator))
        .scaleEffect(isPressed ? 0.94 : 1)
        .offset(y: isPressed ? 1 : 0)
    }
}

// MARK: Media

private struct MediaDemo: View {
    var body: some View {
        NotchStage(width: 300, height: 30) {
            HStack {
                Artwork(size: 18)
                Spacer()
                Bars(height: 14)
            }
        }
    }
}

// MARK: Devices and calendar: a compact notification that comes and goes

private struct PulseDemo<Leading: View, Trailing: View>: View {
    let width: CGFloat
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing
    @State private var shown = false

    var body: some View {
        NotchStage(width: shown ? width : 180, height: 30) {
            if shown {
                HStack {
                    leading
                    Spacer()
                    trailing
                }
                .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(shown ? 2.6 : 1.0))
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { shown.toggle() }
            }
        }
    }
}

// MARK: Weather

private struct WeatherDemo: View {
    @State private var shown = false

    var body: some View {
        NotchStage(width: shown ? 380 : 180, height: shown ? 120 : 30) {
            if shown {
                HStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tuesday").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                        Text("15").font(.system(size: 30, weight: .semibold))
                    }
                    Spacer()
                    Image(systemName: "cloud.sun.fill")
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 30))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("21°").font(.system(size: 24, weight: .semibold))
                        Text("H 24°  L 14°").font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                    }
                }
                .padding(.top, 36)
                .padding(.horizontal, 8)
                .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .top)))
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(shown ? 2.8 : 1.0))
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { shown.toggle() }
            }
        }
    }
}
