import AppKit
import Observation
import os
import EeeilandCore
import EeeilandSystem

/// Lock-screen state: the `.locked` live activity, the `.unlocked` notification, lock/unlock sounds, and the
/// lock-screen widgets window. Windows reach the lock screen through `LockSpace`, a private SkyLight Space;
/// without it the activity and sounds still work but nothing draws over the lock screen.
@MainActor
@Observable
final class LockManager {
    private(set) var isLocked = false
    /// Private SkyLight lock-screen space available (Diagnostics).
    private(set) var isLockSpaceAvailable = false
    @ObservationIgnored weak var services: AppServices?
    @ObservationIgnored private let engine: NotchEngine
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let sounds: SoundPlayer
    @ObservationIgnored private let monitor: LockMonitoring
    @ObservationIgnored private var space: LockSpace?
    @ObservationIgnored private var widgets: LockScreenWidgetsController?
    @ObservationIgnored private var notchWindows: [WeakWindow] = []
    @ObservationIgnored private var movedWindows: [WeakWindow] = []
    @ObservationIgnored private var isStarted = false
    @ObservationIgnored private var fakeUnlock: DispatchWorkItem?
    @ObservationIgnored private let log = Logger(subsystem: "com.eeeiland.app", category: "LockManager")

    private struct WeakWindow { weak var window: NSWindow? }

    static let fakeLockDuration: TimeInterval = 4

    init(engine: NotchEngine, settings: SettingsStore, sounds: SoundPlayer, monitor: LockMonitoring = LockMonitor()) {
        self.engine = engine; self.settings = settings; self.sounds = sounds; self.monitor = monitor
        monitor.onChange = { [weak self] locked in
            MainActor.assumeIsolated { self?.lockChanged(locked) }
        }
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        let space = LockSpace()
        isLockSpaceAvailable = space.isAvailable
        self.space = space.isAvailable ? space : nil
        let lockedNow = monitor.start()
        if lockedNow && settings.settings.enableLockScreen {
            // Launched while locked (e.g. login item restored behind the lock screen): no sound or notification.
            isLocked = true
            engine.setActivity(.locked, active: true)
            enterLockScreen()
        }
    }

    func stop() {
        monitor.stop()
        if isLocked { leaveLockScreen() }
        engine.setActivity(.locked, active: false)
        isLocked = false
        space?.destroy()
        space = nil
        widgets?.close()
        widgets = nil
        isStarted = false
    }

    func settingsChanged() {
        let s = settings.settings
        if !s.enableLockScreen, isLocked {
            leaveLockScreen()
            engine.setActivity(.locked, active: false)
            isLocked = false
        }
        if isLocked { updateWidgets() }
    }

    /// Lets the notch panels show on the lock screen too (no-op when the space is unavailable).
    func registerNotchWindow(_ window: NSWindow) {
        notchWindows.removeAll { $0.window == nil || $0.window === window }
        notchWindows.append(WeakWindow(window: window))
        if isLocked, space != nil { move(window, intoSpace: true) }
    }

    func unregisterNotchWindow(_ window: NSWindow) {
        if movedWindows.contains(where: { $0.window === window }) { move(window, intoSpace: false) }
        notchWindows.removeAll { $0.window == nil || $0.window === window }
    }

    /// Debug: the lock flow for `fakeLockDuration` seconds, with the widgets as an ordinary window (no
    /// private Space) so they can be checked without locking the Mac.
    func fakeLock() {
        guard !isLocked else { return }
        fakeUnlock?.cancel()
        isLocked = true
        engine.setActivity(.locked, active: true)
        if settings.settings.plays(settings.settings.lockSounds) { sounds.play(.lock) }
        if settings.settings.lockScreenWidgets { widgetsController().show(inLockSpace: nil) }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.isLocked else { return }
                self.widgets?.hide()
                self.didUnlock()
            }
        }
        fakeUnlock = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.fakeLockDuration, execute: work)
    }

    // MARK: Private

    private func lockChanged(_ locked: Bool) {
        guard settings.settings.enableLockScreen else { return }
        fakeUnlock?.cancel()
        fakeUnlock = nil
        if locked {
            guard !isLocked else { return }
            isLocked = true
            engine.setActivity(.locked, active: true)
            if settings.settings.plays(settings.settings.lockSounds) { sounds.play(.lock) }
            enterLockScreen()
        } else {
            guard isLocked else { return }
            leaveLockScreen()
            didUnlock()
        }
    }

    private func didUnlock() {
        isLocked = false
        engine.setActivity(.locked, active: false)
        engine.present(.unlocked, duration: Durations.unlocked)
        if settings.settings.plays(settings.settings.lockSounds) { sounds.play(.unlock) }
    }

    private func enterLockScreen() {
        guard let space else { return }
        for w in notchWindows.compactMap(\.window) { move(w, intoSpace: true) }
        updateWidgets()
        space.show()
    }

    private func leaveLockScreen() {
        widgets?.hide()
        for w in movedWindows.compactMap(\.window) { move(w, intoSpace: false) }
        movedWindows.removeAll()
        space?.hide()
    }

    private func updateWidgets() {
        let s = settings.settings
        if s.lockScreenWidgets, let space {
            widgetsController().show(inLockSpace: space)
        } else {
            widgets?.hide()
        }
    }

    private func widgetsController() -> LockScreenWidgetsController {
        if let widgets { return widgets }
        let c = LockScreenWidgetsController(manager: self)
        widgets = c
        return c
    }

    private func move(_ window: NSWindow, intoSpace: Bool) {
        guard let space, window.windowNumber > 0 else { return }
        if intoSpace {
            space.add(windowNumber: window.windowNumber)
            movedWindows.removeAll { $0.window == nil || $0.window === window }
            movedWindows.append(WeakWindow(window: window))
        } else {
            space.remove(windowNumber: window.windowNumber)
            movedWindows.removeAll { $0.window == nil || $0.window === window }
            // Re-applying the collection behavior makes the WindowServer put the window back on every Space.
            let behavior = window.collectionBehavior
            window.collectionBehavior = []
            window.collectionBehavior = behavior
            if window.isVisible { window.orderFrontRegardless() }
        }
    }
}
