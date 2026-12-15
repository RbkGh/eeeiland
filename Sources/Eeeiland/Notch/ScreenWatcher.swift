import AppKit
import CoreGraphics
import os
import EeeilandCore

/// Watches the frontmost app for the hide rules: which displays it covers with a fullscreen window
/// and whether it is a game. Re-checks on app activation and Space changes, and polls once a second
/// only while the frontmost app is fullscreen or has a screen-sized window (borderless games and
/// videos can go fullscreen without a Space change).
@MainActor
final class ScreenWatcher {
    struct State: Equatable {
        var fullscreenDisplays: Set<UInt32> = []
        var frontmostIsGame = false
    }

    private(set) var state = State()
    var onChange: ((State) -> Void)?
    /// While false nothing is observed and the state is empty.
    var isEnabled = false {
        didSet {
            guard isEnabled != oldValue else { return }
            isEnabled ? start() : stop()
        }
    }

    private var observers: [NSObjectProtocol] = []
    private var pollTimer: Timer?
    private var gameCache: [String: Bool] = [:]
    private let log = Logger(subsystem: "com.eeeiland.app", category: "ScreenWatcher")

    private func start() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.check()
                    // Space switches animate; look again once the windows have settled.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { MainActor.assumeIsolated { self?.check() } }
                }
            })
        }
        check()
    }

    private func stop() {
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers = []
        setPolling(false)
        publish(State())
    }

    func check() {
        guard isEnabled else { return }
        guard let app = NSWorkspace.shared.frontmostApplication else {
            setPolling(false)
            publish(State())
            return
        }
        let (fullscreen, candidate) = fullscreenDisplays(pid: app.processIdentifier)
        setPolling(candidate || !fullscreen.isEmpty)
        publish(State(fullscreenDisplays: fullscreen, frontmostIsGame: isGame(app)))
    }

    private func publish(_ next: State) {
        guard next != state else { return }
        state = next
        log.info("fullscreen displays \(next.fullscreenDisplays.sorted(), privacy: .public), game \(next.frontmostIsGame, privacy: .public)")
        onChange?(next)
    }

    private func setPolling(_ on: Bool) {
        if on, pollTimer == nil {
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.check() }
            }
            RunLoop.main.add(timer, forMode: .common)
            pollTimer = timer
        } else if !on {
            pollTimer?.invalidate()
            pollTimer = nil
        }
    }

    // MARK: Detection

    private func isGame(_ app: NSRunningApplication) -> Bool {
        let key = app.bundleIdentifier ?? app.bundleURL?.path ?? "\(app.processIdentifier)"
        if let cached = gameCache[key] { return cached }
        let category = app.bundleURL.flatMap { Bundle(url: $0) }?
            .object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
        let game = HideRules.isGameCategory(category)
        gameCache[key] = game
        return game
    }

    /// Displays covered by a window of `pid`, plus whether any of its windows is screen-sized
    /// (a candidate worth polling).
    private func fullscreenDisplays(pid: pid_t) -> (Set<UInt32>, Bool) {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return ([], false) }
        let screens = Self.screens()
        let menuLevel = Int(CGWindowLevelForKey(.mainMenuWindow))
        let menuBars: [CGRect] = list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? NSNumber)?.intValue == menuLevel,
                  let dict = info[kCGWindowBounds as String] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: dict as CFDictionary)
        }
        var covered: Set<UInt32> = []
        var candidate = false
        for info in list {
            guard (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else { continue }
            if let alpha = info[kCGWindowAlpha as String] as? NSNumber, alpha.doubleValue <= 0 { continue }
            for screen in screens {
                let menuBarVisible = menuBars.contains { $0.intersects(screen.frame) }
                if HideRules.covers(window: bounds, screen: screen.frame, topInset: screen.topInset,
                                    menuBarVisible: menuBarVisible) {
                    covered.insert(screen.id)
                } else if bounds.width >= screen.frame.width * 0.9, bounds.height >= screen.frame.height * 0.8 {
                    candidate = true
                }
            }
        }
        return (covered, candidate)
    }

    /// Screens in CG global coordinates (origin at the top-left of the primary display).
    private static func screens() -> [(id: UInt32, frame: CGRect, topInset: CGFloat)] {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return [] }
        return NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            let f = screen.frame
            let frame = CGRect(x: f.minX, y: primaryHeight - f.maxY, width: f.width, height: f.height)
            return (number.uint32Value, frame, screen.safeAreaInsets.top)
        }
    }
}
