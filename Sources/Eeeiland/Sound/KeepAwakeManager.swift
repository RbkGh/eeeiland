import Foundation
import Observation
import EeeilandCore

/// STUB: owned by the Focus/Lock/Sounds work item.
@MainActor
@Observable
final class KeepAwakeManager {
    private(set) var isOn = false
    @ObservationIgnored private let engine: NotchEngine
    @ObservationIgnored private let settings: SettingsStore
    init(engine: NotchEngine, settings: SettingsStore) { self.engine = engine; self.settings = settings }
    func start() {}
    func set(_ on: Bool) {}
    func toggle() { set(!isOn) }
}
