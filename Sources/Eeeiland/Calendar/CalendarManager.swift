import Foundation
import Observation
import EeeilandCore

/// STUB: owned by the Calendar/Weather work item.
@MainActor
@Observable
final class CalendarManager {
    /// Upcoming (and ongoing) events of today and tomorrow, sorted by start.
    private(set) var events: [CalendarEvent] = []
    /// The event the `.calendar` live activity / peek is about.
    private(set) var activityEvent: CalendarEvent?
    private(set) var authorization: PermissionState = .notDetermined
    /// Calendars available for the exclusion list: (id, title, colorHex).
    private(set) var calendars: [(id: String, title: String, colorHex: String?)] = []

    @ObservationIgnored private let engine: NotchEngine
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let sounds: SoundPlayer

    init(engine: NotchEngine, settings: SettingsStore, sounds: SoundPlayer) {
        self.engine = engine; self.settings = settings; self.sounds = sounds
    }
    func start() {}
    func stop() {}
    func settingsChanged() {}
    func requestAccess() {}
    func open(_ event: CalendarEvent) {}
    func join(_ event: CalendarEvent) {}
    func fakeUpcomingEvent() {}
    func fakeTimeToLeave() {}
}
