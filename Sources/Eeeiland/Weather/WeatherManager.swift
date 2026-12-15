import Foundation
import Observation
import EeeilandCore

/// STUB: owned by the Calendar/Weather work item.
@MainActor
@Observable
final class WeatherManager {
    private(set) var current: WeatherSnapshot?
    private(set) var locationAuthorization: PermissionState = .notDetermined
    @ObservationIgnored private let settings: SettingsStore
    init(settings: SettingsStore) { self.settings = settings }
    func start() {}
    func stop() {}
    func settingsChanged() {}
    func refresh() {}
    func requestLocationAccess() {}
}
