import AppKit
import EeeilandCore

/// Renders the README screenshots: with `EEEILAND_SCREENSHOTS=<dir>` set, the app starts with demo
/// data only (no real track, calendar, weather, location or Bluetooth names), steps the notch through
/// a fixed list of states, saves each as `<dir>/<name>.png` (drawn by AppKit, at the display's
/// backing scale) and quits. `scripts/screenshots.sh` runs it and frames the results.
@MainActor
final class ScreenshotMode {
    static var outputDirectory: URL? {
        ProcessInfo.processInfo.environment["EEEILAND_SCREENSHOTS"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    private let services: AppServices
    private let coordinator: NotchCoordinator
    private let directory: URL

    init(services: AppServices, coordinator: NotchCoordinator, directory: URL) {
        self.services = services
        self.coordinator = coordinator
        self.directory = directory
    }

    private struct Step {
        let name: String
        let action: @MainActor (AppServices) -> Void
    }

    func run() {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        injectDemoData()
        let engine = services.engine
        let steps: [Step] = [
            Step(name: "music-compact") { _ in engine.collapse() },
            Step(name: "music-expanded") { _ in engine.expand(to: .nowPlaying) },
            Step(name: "calendar-expanded") { _ in engine.expand(to: .calendar) },
            Step(name: "home") { [self] _ in addEveningEvent(); engine.expand(to: .home) },
            Step(name: "volume") { s in engine.collapse(); s.engine.present(.volume(level: 0.62, muted: false), duration: 60) },
            Step(name: "airpods") { s in s.engine.present(.deviceConnected(Self.airPods), duration: 60) },
            Step(name: "charging") { s in s.engine.present(.charging(level: 0.72), duration: 60) },
            Step(name: "focus") { s in
                s.engine.present(.focus(FocusMode.resolve(identifier: "com.apple.donotdisturb.mode.work", name: nil), on: true),
                                 duration: 60)
            },
            Step(name: "time-to-leave") { s in s.engine.present(.timeToLeave(title: "Lunch with Ama", minutes: 12), duration: 60) },
        ]
        // Let the demo data settle (artwork colors, calendar activity) before the first shot.
        perform(steps, at: 0, after: 3.5)
    }

    private func perform(_ steps: [Step], at index: Int, after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [self] in
            guard index < steps.count else {
                NSApp.terminate(nil)
                return
            }
            let step = steps[index]
            services.engine.dismissNotification()
            step.action(services)
            // Long enough for the spring animations and the content cross-fade to finish.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [self] in
                save(step.name)
                perform(steps, at: index + 1, after: 0.2)
            }
        }
    }

    private func save(_ name: String) {
        guard let rep = coordinator.snapshot(), let png = rep.representation(using: .png, properties: [:]) else {
            print("screenshot \(name): no notch to capture")
            return
        }
        let url = directory.appendingPathComponent("\(name).png")
        do {
            try png.write(to: url)
            print("screenshot \(name): \(url.path)")
        } catch {
            print("screenshot \(name): \(error.localizedDescription)")
        }
    }

    // MARK: Demo data

    private static let airPods = BluetoothDevice(address: "demo", name: "AirPods Pro", kind: .airpodsPro,
                                                 battery: DeviceBattery(left: 92, right: 88, case: 64))

    private var demoEvents: [CalendarEvent] = []

    /// Two events now (the expanded calendar fits two rows), then the track, so music is the most
    /// recent live activity when the first shot is taken.
    private func injectDemoData() {
        let now = Date()
        let zoom = URL(string: "https://zoom.us/j/1234567890")!
        func at(_ minutes: Double) -> Date { now.addingTimeInterval(minutes * 60) }
        demoEvents = [
            CalendarEvent(id: "demo-1", title: "Design Review", start: at(8), end: at(38), colorHex: "#FF9F0A",
                          calendarID: "demo", location: "Zoom", url: zoom,
                          meeting: MeetingLink(service: .zoom, url: zoom)),
            CalendarEvent(id: "demo-2", title: "Lunch with Ama", start: at(95), end: at(155), colorHex: "#30D158",
                          calendarID: "demo", location: "Kitchen Table, Osu"),
        ]
        services.calendar.injectDemoEvents(demoEvents)
        services.weather.injectDemo(WeatherSnapshot(
            temperature: 29, code: 2, isDay: true, high: 31, low: 24, precipitationProbability: 10,
            locationName: "Accra", fetchedAt: now))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [self] in
            services.media.injectFake(Track(
                title: "Midnight Drive", artist: "Neon Coast", album: "Coastlines", duration: 214, elapsed: 71,
                timestamp: Date(), rate: 1, isPlaying: true, artwork: Self.artwork()))
        }
    }

    private func addEveningEvent() {
        let start = Date().addingTimeInterval(4 * 3600)
        demoEvents.append(CalendarEvent(id: "demo-3", title: "Gym", start: start, end: start.addingTimeInterval(3600),
                                        colorHex: "#BF5AF2", calendarID: "demo"))
        services.calendar.injectDemoEvents(demoEvents)
    }

    /// A made-up album cover: a warm gradient with a soft sun, as PNG data.
    private static func artwork() -> Data? {
        let size = NSSize(width: 300, height: 300)
        let image = NSImage(size: size, flipped: false) { rect in
            NSGradient(colors: [NSColor(red: 1, green: 0.42, blue: 0.62, alpha: 1),
                                NSColor(red: 0.45, green: 0.24, blue: 0.95, alpha: 1),
                                NSColor(red: 0.08, green: 0.06, blue: 0.3, alpha: 1)])?.draw(in: rect, angle: -70)
            NSColor(red: 1, green: 0.85, blue: 0.45, alpha: 0.95).setFill()
            NSBezierPath(ovalIn: NSRect(x: 90, y: 110, width: 120, height: 120)).fill()
            NSColor(red: 0.08, green: 0.05, blue: 0.25, alpha: 0.85).setFill()
            NSBezierPath(rect: NSRect(x: 0, y: 0, width: 300, height: 120)).fill()
            return true
        }
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}
