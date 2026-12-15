import AppKit
import SwiftUI
import EeeilandCore

/// Row of frosted cards shown on the lock screen. Each card has its own `lockWidget*` toggle and hides when
/// it has nothing to show.
struct LockScreenWidgetsView: View {
    let services: AppServices
    let model: LockWidgetsModel

    var body: some View {
        let s = services.settings.settings
        HStack(alignment: .center, spacing: 12) {
            if s.lockWidgetNowPlaying, let track = services.media.track {
                NowPlayingCard(track: track, media: services.media)
            }
            if s.lockWidgetCalendar, let event = services.calendar.events.first(where: { $0.end > Date() }) {
                EventCard(event: event)
            }
            if s.lockWidgetWeather, let weather = services.weather.current {
                WeatherCard(weather: weather, unit: s.temperatureUnit)
            }
            if s.lockWidgetFocus, let focus = services.focus.current {
                SmallCard(symbol: FocusSymbol.name(for: focus), tint: FocusSymbol.tint(for: focus),
                          value: focus.name, caption: "Focus")
            }
            if s.lockWidgetBattery, let battery = model.battery {
                BatteryCard(battery: battery)
            }
            if s.lockWidgetDevices, !model.devices.isEmpty {
                DevicesCard(devices: Array(model.devices.prefix(3)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.25), value: services.media.track?.identity)
    }
}

// MARK: - Card chrome

private struct Card<Content: View>: View {
    var width: CGFloat?
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(14)
            .frame(width: width, height: 104)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.12)))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
    }
}

private struct SmallCard: View {
    let symbol: String
    var tint: Color = .white
    let value: String
    let caption: String

    var body: some View {
        Card(width: 116) {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(tint)
                    .symbolRenderingMode(.hierarchical)
                Spacer(minLength: 0)
                Text(value)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(caption)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Now playing

private struct NowPlayingCard: View {
    let track: Track
    let media: MediaManager

    var body: some View {
        Card(width: 330) {
            HStack(spacing: 12) {
                ArtworkView(data: track.artwork, size: 76, cornerRadius: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Text(track.artist)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    HStack(spacing: 22) {
                        control("backward.fill", size: 15) { media.send(.previousTrack) }
                        control(track.isPlaying ? "pause.fill" : "play.fill", size: 19) { media.send(.togglePlayPause) }
                        control("forward.fill", size: 15) { media.send(.nextTrack) }
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func control(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 28, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Calendar

private struct EventCard: View {
    let event: CalendarEvent

    var body: some View {
        Card(width: 210) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(hex: event.colorHex) ?? .red)
                    Text(dayLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Capsule().fill(Color(hex: event.colorHex) ?? .red).frame(width: 3, height: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(event.title)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Text(timeLabel)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var dayLabel: String {
        let cal = Calendar.current
        if cal.isDateInToday(event.start) { return "Today" }
        if cal.isDateInTomorrow(event.start) { return "Tomorrow" }
        return event.start.formatted(.dateTime.weekday(.wide))
    }

    private var timeLabel: String {
        if event.isAllDay { return "All day" }
        let now = Date()
        if event.start <= now { return "Now · until \(event.end.formatted(date: .omitted, time: .shortened))" }
        let minutes = Int(event.start.timeIntervalSince(now) / 60)
        if minutes < 60 { return minutes <= 0 ? "Now" : "in \(minutes) min" }
        return "\(event.start.formatted(date: .omitted, time: .shortened)) – "
            + event.end.formatted(date: .omitted, time: .shortened)
    }
}

// MARK: - Weather

private struct WeatherCard: View {
    let weather: WeatherSnapshot
    let unit: TemperatureUnit

    var body: some View {
        SmallCard(symbol: Self.symbol(code: weather.code, isDay: weather.isDay), tint: .white,
                  value: format(weather.temperature),
                  caption: "H \(format(weather.high))  L \(format(weather.low))")
    }

    private var fahrenheit: Bool {
        switch unit {
        case .celsius: false
        case .fahrenheit: true
        case .auto: Locale.current.measurementSystem == .us
        }
    }

    private func format(_ celsius: Double) -> String {
        let v = fahrenheit ? celsius * 9 / 5 + 32 : celsius
        return "\(Int(v.rounded()))°"
    }

    /// WMO weather interpretation codes → SF Symbols.
    static func symbol(code: Int, isDay: Bool) -> String {
        switch code {
        case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...57: "cloud.drizzle.fill"
        case 61...67, 80...82: "cloud.rain.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 95...99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }
}

// MARK: - Battery and devices

private struct BatteryCard: View {
    let battery: BatteryState

    var body: some View {
        SmallCard(symbol: symbol, tint: tint, value: "\(Int((battery.level * 100).rounded()))%", caption: caption)
    }

    private var symbol: String {
        if battery.isCharging { return "battery.100percent.bolt" }
        switch battery.level {
        case ..<0.13: return "battery.0percent"
        case ..<0.38: return "battery.25percent"
        case ..<0.63: return "battery.50percent"
        case ..<0.88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    private var tint: Color {
        if battery.isCharging { return .green }
        return battery.level <= 0.2 ? .red : .white
    }

    private var caption: String {
        if battery.isCharging { return "Charging" }
        return battery.isPluggedIn ? "Power Adapter" : "Battery"
    }
}

private struct DevicesCard: View {
    let devices: [BluetoothDevice]

    var body: some View {
        Card(width: 200) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(devices, id: \.address) { device in
                    HStack(spacing: 8) {
                        Image(systemName: Self.symbol(for: device))
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 18)
                        Text(device.name)
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        if let text = Self.batteryText(device.battery) {
                            Text(text)
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: devices.count == 1 ? .leading : .topLeading)
        }
    }

    private static func symbol(for device: BluetoothDevice) -> String {
        let name = device.kind.symbolName
        return NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil ? name : DeviceKind.other.symbolName
    }

    /// The lowest bud (or the single battery): the number that matters at a glance.
    private static func batteryText(_ b: DeviceBattery?) -> String? {
        guard let b else { return nil }
        let buds = [b.left, b.right].compactMap { $0 }
        if let low = buds.min() { return "\(low)%" }
        return b.single.map { "\($0)%" }
    }
}

// MARK: - Helpers

private extension Color {
    /// "#RRGGBB" → Color.
    init?(hex: String?) {
        guard var s = hex?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }
}
