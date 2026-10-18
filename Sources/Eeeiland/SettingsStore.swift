import Foundation
import Observation
import EeeilandCore

/// Observable wrapper around `Settings`; persists to `UserDefaults` on every change.
@MainActor
@Observable
final class SettingsStore {
    var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            settings.save(to: defaults)
            onChange?(oldValue, settings)
        }
    }

    @ObservationIgnored var onChange: ((_ old: Settings, _ new: Settings) -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.settings = Settings.load(from: defaults)
    }
}
