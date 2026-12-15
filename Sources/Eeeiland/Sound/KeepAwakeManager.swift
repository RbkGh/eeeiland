import Foundation
import Observation
import EeeilandCore
import EeeilandSystem

/// Keeps the display awake with a power assertion; the state survives relaunches (`settings.keepAwake`).
@MainActor
@Observable
final class KeepAwakeManager {
    private(set) var isOn = false
    @ObservationIgnored private let engine: NotchEngine
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let assertion = KeepAwake()

    init(engine: NotchEngine, settings: SettingsStore) { self.engine = engine; self.settings = settings }

    /// Restores the persisted state without a notification.
    func start() {
        apply(settings.settings.keepAwake)
    }

    func set(_ on: Bool) {
        apply(on)
        if settings.settings.keepAwake != isOn { settings.settings.keepAwake = isOn }
        engine.present(.keepAwake(on: isOn), duration: Durations.keepAwake)
    }

    func toggle() { set(!isOn) }

    private func apply(_ on: Bool) {
        if on { assertion.enable() } else { assertion.disable() }
        isOn = assertion.isActive
    }
}
