import Foundation
import Observation
import os
import EeeilandCore
import EeeilandSystem

/// Follows the active Focus mode through the Focus daemon's log and shows `.focus(mode, on:)`.
/// Initial state comes from the DoNotDisturb database when it is readable (Full Disk Access); otherwise
/// the first change seen in the log establishes it.
@MainActor
@Observable
final class FocusManager {
    private(set) var current: FocusMode?
    /// True when log streaming runs (Diagnostics).
    private(set) var isMonitoring = false
    /// The DoNotDisturb database was readable at start (Diagnostics: Full Disk Access).
    private(set) var isDatabaseReadable = false

    @ObservationIgnored private let engine: NotchEngine
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let sounds: SoundPlayer
    @ObservationIgnored private let monitor: FocusMonitoring
    @ObservationIgnored private var tracker = FocusTracker()
    /// An "off" is held briefly: switching modes logs the old one ending right before the new one starts.
    @ObservationIgnored private var pendingOff: DispatchWorkItem?
    @ObservationIgnored private let log = Logger(subsystem: "com.eeeiland.app", category: "FocusManager")

    static let offHold: TimeInterval = 0.4

    init(engine: NotchEngine, settings: SettingsStore, sounds: SoundPlayer, monitor: FocusMonitoring = FocusMonitor()) {
        self.engine = engine; self.settings = settings; self.sounds = sounds; self.monitor = monitor
        monitor.onMessage = { [weak self] message in
            MainActor.assumeIsolated { self?.handle(message) }
        }
    }

    func start() {
        guard settings.settings.enableFocus, !isMonitoring else { return }
        if let snapshot = FocusDatabase.read() {
            isDatabaseReadable = true
            tracker.infos = snapshot.infos
            tracker.reset(to: snapshot.active)
        } else {
            isDatabaseReadable = false
            log.info("DoNotDisturb database unreadable (no Full Disk Access); waiting for log events")
        }
        current = tracker.current
        monitor.start()
        isMonitoring = monitor.isRunning
    }

    func stop() {
        monitor.stop()
        isMonitoring = false
        pendingOff?.cancel()
        pendingOff = nil
        tracker.reset(to: nil)
        current = nil
    }

    func settingsChanged() {
        if settings.settings.enableFocus { start() } else if isMonitoring { stop() }
    }

    /// From `eeeiland://focus?on=…&name=…` (e.g. a Shortcuts Focus automation).
    func setFromDeepLink(on: Bool, name: String?) {
        guard settings.settings.enableFocus else { return }
        if on {
            apply(.on(identifier: Self.identifier(forName: name), name: name))
        } else {
            apply(.off(identifier: nil))
        }
    }

    /// Debug: toggles a fake Work focus.
    func fakeFocus() {
        let work = "com.apple.donotdisturb.mode.work"
        apply(tracker.current == nil ? .on(identifier: work, name: nil) : .off(identifier: nil))
    }

    // MARK: Private

    private func handle(_ message: String) {
        guard let event = FocusLogParser.parse(message) else { return }
        apply(event)
    }

    private func apply(_ event: FocusLogEvent) {
        guard let kind = tracker.apply(event) else { return }
        current = tracker.current
        guard case let .focus(mode, on) = kind else { return }
        log.info("focus \(mode.identifier, privacy: .public) \(on ? "on" : "off", privacy: .public)")
        pendingOff?.cancel()
        pendingOff = nil
        if on {
            present(kind, mode: mode, on: true)
        } else {
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.tracker.current == nil else { return }
                    self.present(kind, mode: mode, on: false)
                }
            }
            pendingOff = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.offHold, execute: work)
        }
    }

    private func present(_ kind: NotificationKind, mode: FocusMode, on: Bool) {
        engine.present(kind, duration: Durations.focus)
        if on, mode.isSleep, settings.settings.plays(settings.settings.sleepFocusSound) { sounds.play(.sleep) }
    }

    /// A known mode whose name matches (case-insensitive), else a custom identifier derived from the name.
    static func identifier(forName name: String?) -> String {
        guard let name = name?.trimmingCharacters(in: .whitespaces), !name.isEmpty else {
            return FocusMode.doNotDisturb.identifier
        }
        if let known = FocusMode.known.values.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            return known.identifier
        }
        if name.caseInsensitiveCompare("DND") == .orderedSame { return FocusMode.doNotDisturb.identifier }
        return "eeeiland.deeplink." + name.lowercased().replacingOccurrences(of: " ", with: "-")
    }
}
