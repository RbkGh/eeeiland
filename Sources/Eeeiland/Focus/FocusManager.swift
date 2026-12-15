import Foundation
import Observation
import EeeilandCore

/// STUB: owned by the Focus/Lock/Sounds work item.
@MainActor
@Observable
final class FocusManager {
    private(set) var current: FocusMode?
    /// True when log streaming runs (Diagnostics).
    private(set) var isMonitoring = false
    @ObservationIgnored private let engine: NotchEngine
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let sounds: SoundPlayer
    init(engine: NotchEngine, settings: SettingsStore, sounds: SoundPlayer) {
        self.engine = engine; self.settings = settings; self.sounds = sounds
    }
    func start() {}
    func stop() {}
    func settingsChanged() {}
    /// From `eeeiland://focus?on=…&name=…`.
    func setFromDeepLink(on: Bool, name: String?) {}
    func fakeFocus() {}
}
