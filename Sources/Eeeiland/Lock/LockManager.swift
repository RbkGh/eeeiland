import AppKit
import Observation
import EeeilandCore

/// STUB: owned by the Focus/Lock/Sounds work item.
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
    init(engine: NotchEngine, settings: SettingsStore, sounds: SoundPlayer) {
        self.engine = engine; self.settings = settings; self.sounds = sounds
    }
    func start() {}
    func stop() {}
    func settingsChanged() {}
    /// Lets the notch panels show on the lock screen too (no-op when the space is unavailable).
    func registerNotchWindow(_ window: NSWindow) {}
    func unregisterNotchWindow(_ window: NSWindow) {}
    func fakeLock() {}
}
