import AppKit
import Foundation
import Observation
import EeeilandCore
import EeeilandSystem
import os

/// Loads today's and tomorrow's events, drives the `.calendar` live activity and quick peek, the time-to-leave
/// notification and the hourly chime. Policy lives in `CalendarPolicy` / `TimeToLeavePolicy` (Core).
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
    @ObservationIgnored private let store: CalendarStoring
    @ObservationIgnored private let location: LocationProviding
    @ObservationIgnored private let travel: TravelTimeEstimating
    @ObservationIgnored private let scheduler: Scheduler
    @ObservationIgnored private let log = Logger(subsystem: "com.eeeiland.app", category: "CalendarManager")

    @ObservationIgnored private var started = false
    @ObservationIgnored private var observing = false
    @ObservationIgnored private var storeEvents: [CalendarEvent] = []
    @ObservationIgnored private var fakeEvents: [CalendarEvent] = []
    @ObservationIgnored private var leavePolicy = TimeToLeavePolicy()
    /// Travel estimates per event id with the time they were computed.
    @ObservationIgnored private var travelCache: [String: (seconds: TimeInterval, at: Date)] = [:]
    @ObservationIgnored private var travelInFlight: Set<String> = []
    @ObservationIgnored private var applied: Snapshot?

    @ObservationIgnored private var refreshTimer: Cancellable?
    @ObservationIgnored private var transitionTimer: Cancellable?
    @ObservationIgnored private var leaveTimer: Cancellable?
    @ObservationIgnored private var chimeTimer: Cancellable?
    @ObservationIgnored private var notificationTokens: [(NotificationCenter, NSObjectProtocol)] = []

    private static let fakeCalendarID = "eeeiland.fake"
    private static let refreshInterval: TimeInterval = 5 * 60
    private static let travelMaxAge: TimeInterval = 10 * 60
    /// Timers fire a little after the boundary so `now` is on the far side of it.
    private static let slop: TimeInterval = 0.5

    /// The settings this manager reacts to.
    private struct Snapshot: Equatable {
        var enabled: Bool, excluded: [String], lead: Double, during: Bool, timeToLeave: Bool,
            transport: TransportType, buffer: Double, chime: Bool

        init(_ s: Settings) {
            enabled = s.enableCalendar; excluded = s.excludedCalendarIDs; lead = s.eventLeadMinutes
            during = s.activityDuringEvents; timeToLeave = s.timeToLeave; transport = s.transportType
            buffer = s.leaveBufferMinutes; chime = s.plays(s.hourlyChime)
        }
    }

    init(engine: NotchEngine, settings: SettingsStore, sounds: SoundPlayer,
         store: CalendarStoring = CalendarStore(), location: LocationProviding = LocationProvider(),
         travel: TravelTimeEstimating = TravelTimeEstimator(), scheduler: Scheduler? = nil) {
        self.engine = engine; self.settings = settings; self.sounds = sounds
        self.store = store; self.location = location; self.travel = travel; self.scheduler = scheduler ?? MainQueueScheduler()
        self.authorization = store.authorization()
    }

    // MARK: Lifecycle

    func start() {
        guard !started else { return }
        started = true
        store.onChange = { [weak self] in MainActor.assumeIsolated { self?.reload() } }
        let workspace = NSWorkspace.shared.notificationCenter
        notificationTokens = [
            (workspace, workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) {
                [weak self] _ in MainActor.assumeIsolated { self?.wokeOrDayChanged() }
            }),
            (NotificationCenter.default, NotificationCenter.default.addObserver(
                forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.wokeOrDayChanged() }
                }),
        ]
        apply(Snapshot(settings.settings))
    }

    func stop() {
        guard started else { return }
        started = false
        for (center, token) in notificationTokens { center.removeObserver(token) }
        notificationTokens = []
        store.onChange = nil
        store.stop()
        observing = false
        chimeTimer?.cancel(); chimeTimer = nil
        fakeEvents = []
        clearEvents()
        applied = nil
    }

    func settingsChanged() {
        guard started else { return }
        let snapshot = Snapshot(settings.settings)
        guard snapshot != applied else { return }
        apply(snapshot)
    }

    private func apply(_ snapshot: Snapshot) {
        let old = applied
        applied = snapshot
        if snapshot.chime != old?.chime { scheduleChime() }
        guard snapshot.enabled else {
            if observing { store.stop(); observing = false }
            clearEvents()
            return
        }
        if !observing { store.start(); observing = true }
        if old == nil || old?.enabled != true || old?.excluded != snapshot.excluded {
            reload()
        } else {
            if old?.transport != snapshot.transport { travelCache = [:] }
            evaluate()
        }
    }

    private func wokeOrDayChanged() {
        // Dispatch timers use the uptime clock, which stops during sleep: reschedule everything.
        scheduleChime()
        reload()
    }

    private func clearEvents() {
        refreshTimer?.cancel(); refreshTimer = nil
        transitionTimer?.cancel(); transitionTimer = nil
        leaveTimer?.cancel(); leaveTimer = nil
        storeEvents = []
        events = fakeEvents
        evaluate()
    }

    // MARK: Access

    func requestAccess() {
        switch store.authorization() {
        case .notDetermined:
            store.requestAccess { [weak self] state in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.authorization = state
                    self.log.info("Calendar access: \(state.rawValue, privacy: .public)")
                    self.reload()
                }
            }
        case .denied, .restricted:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                NSWorkspace.shared.open(url)
            }
        case .granted:
            reload()
        }
    }

    // MARK: Loading

    /// Re-reads today's and tomorrow's events and re-evaluates everything.
    func reload() {
        authorization = store.authorization()
        refreshTimer?.cancel()
        refreshTimer = nil
        let enabled = started && settings.settings.enableCalendar
        if enabled && authorization == .granted {
            calendars = store.calendars().map { (id: $0.id, title: $0.title, colorHex: $0.colorHex) }
            let now = Date()
            let dayStart = Calendar.current.startOfDay(for: now)
            let end = Calendar.current.date(byAdding: .day, value: 2, to: dayStart) ?? now.addingTimeInterval(2 * 86400)
            storeEvents = store.events(from: dayStart, to: end,
                                       excludingCalendars: Set(settings.settings.excludedCalendarIDs))
        } else {
            storeEvents = []
            calendars = authorization == .granted ? calendars : []
        }
        if enabled {
            refreshTimer = scheduler.schedule(after: Self.refreshInterval) { [weak self] in self?.reload() }
        }
        evaluate()
    }

    /// Recomputes the activity event and the timers from the loaded events and `Date()`.
    private func evaluate() {
        let now = Date()
        fakeEvents.removeAll { $0.end <= now }
        let all = (storeEvents + fakeEvents).sorted { ($0.start, $0.id) < ($1.start, $1.id) }
        let visible = all.filter { $0.end > now }
        if visible != events { events = visible }

        let s = settings.settings
        let lead = s.eventLeadMinutes, during = s.activityDuringEvents
        let next = CalendarPolicy.activityEvent(in: visible, now: now, leadMinutes: lead, duringEvents: during)
        setActivityEvent(next)

        transitionTimer?.cancel()
        transitionTimer = nil
        if let change = CalendarPolicy.nextChange(in: visible, now: now, leadMinutes: lead, duringEvents: during) {
            transitionTimer = scheduler.schedule(after: change.timeIntervalSince(now) + Self.slop) { [weak self] in
                self?.evaluate()
            }
        }
        leavePolicy.retain(only: Set(visible.map(\.id)))
        travelCache = travelCache.filter { id, _ in visible.contains { $0.id == id } }
        checkTimeToLeave(now: now)
    }

    private func setActivityEvent(_ next: CalendarEvent?) {
        let previous = activityEvent
        guard next != previous else { return }
        activityEvent = next
        guard next?.id != previous?.id else { return } // same event, details changed
        if previous != nil { engine.setActivity(.calendar, active: false) }
        guard let next else { return }
        // Deactivating first clears a dismissal of the previous event, so the new one shows.
        engine.setActivity(.calendar, active: true)
        engine.quickPeek(.calendar, duration: Durations.calendarPeek)
        // No sound when the activity was already due long ago (launch, wake, re-enable).
        let s = settings.settings
        let opened = CalendarPolicy.window(for: next, leadMinutes: s.eventLeadMinutes,
                                           duringEvents: s.activityDuringEvents)?.lowerBound
        let fresh = next.calendarID == Self.fakeCalendarID || opened.map { Date().timeIntervalSince($0) < 60 } == true
        if s.plays(s.eventSound), fresh { sounds.play(.event) }
    }

    // MARK: Time to leave

    private func checkTimeToLeave(now: Date) {
        leaveTimer?.cancel()
        leaveTimer = nil
        let s = settings.settings
        guard s.enableCalendar, s.timeToLeave else { return }
        let candidates = events.filter {
            !$0.isAllDay && Self.isPhysical($0) && !leavePolicy.notified.contains($0.id)
                && TimeToLeavePolicy.shouldCheck(start: $0.start, now: now)
        }
        var nextLeave: Date?
        for event in candidates {
            guard let cached = travelCache[event.id], now.timeIntervalSince(cached.at) < Self.travelMaxAge else {
                estimateTravel(for: event)
                continue
            }
            if let minutes = leavePolicy.evaluate(eventID: event.id, start: event.start, travel: cached.seconds,
                                                  bufferMinutes: s.leaveBufferMinutes, now: now) {
                engine.present(.timeToLeave(title: event.title, minutes: minutes), duration: Durations.timeToLeave)
                if s.plays(s.timeToLeaveSound) { sounds.play(.directions) }
                continue
            }
            let leave = TimeToLeavePolicy.leaveDate(start: event.start, travel: cached.seconds,
                                                    bufferMinutes: s.leaveBufferMinutes)
            nextLeave = min(nextLeave ?? leave, leave)
        }
        if let nextLeave {
            leaveTimer = scheduler.schedule(after: max(0, nextLeave.timeIntervalSince(now)) + Self.slop) {
                [weak self] in self?.checkTimeToLeave(now: Date())
            }
        }
    }

    /// Events with a street-like location: no meeting link in the location and not a URL.
    private static func isPhysical(_ event: CalendarEvent) -> Bool {
        guard let loc = event.location, !loc.isEmpty else { return false }
        if loc.contains("://") || MeetingLinkDetector.detect(in: loc) != nil { return false }
        return true
    }

    private func estimateTravel(for event: CalendarEvent) {
        guard !travelInFlight.contains(event.id), let address = event.location,
              location.authorization() == .granted else { return }
        travelInFlight.insert(event.id)
        let transport = settings.settings.transportType
        location.currentLocation { [weak self] origin in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard let origin else { self.travelInFlight.remove(event.id); return }
                self.travel.travelTime(from: origin, to: address, transport: transport) { [weak self] seconds in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.travelInFlight.remove(event.id)
                        guard let seconds else {
                            self.log.info("No travel time for an event; time to leave skipped")
                            return
                        }
                        self.travelCache[event.id] = (seconds, Date())
                        self.checkTimeToLeave(now: Date())
                    }
                }
            }
        }
    }

    // MARK: Hourly chime

    private func scheduleChime() {
        chimeTimer?.cancel()
        chimeTimer = nil
        guard started, settings.settings.plays(settings.settings.hourlyChime) else { return }
        let now = Date()
        let next = CalendarPolicy.nextHour(after: now)
        chimeTimer = scheduler.schedule(after: next.timeIntervalSince(now) + Self.slop) { [weak self] in
            guard let self else { return }
            if self.settings.settings.plays(self.settings.settings.hourlyChime) { self.sounds.play(.chime) }
            self.scheduleChime()
        }
    }

    // MARK: Actions

    /// Opens the event in the calendar app chosen in settings.
    func open(_ event: CalendarEvent) {
        engine.collapse()
        switch settings.settings.calendarApp {
        case .calendar:
            openInCalendar(event)
        case .fantastical:
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.dateFormat = "yyyy-MM-dd"
            if let url = URL(string: "x-fantastical3://show?date=\(fmt.string(from: event.start))"),
               NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
                NSWorkspace.shared.open(url)
            } else {
                openInCalendar(event)
            }
        case .notion:
            if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.cron.electron")
                ?? URL(string: "cron://").flatMap({ NSWorkspace.shared.urlForApplication(toOpen: $0) }) {
                NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
            } else {
                openInCalendar(event)
            }
        }
    }

    private func openInCalendar(_ event: CalendarEvent) {
        if let id = event.eventIdentifier?.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
           let url = URL(string: "ical://ekevent/\(id)?method=show&options=more"),
           NSWorkspace.shared.open(url) {
            return
        }
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// Opens the event's meeting link.
    func join(_ event: CalendarEvent) {
        guard let url = event.meeting?.url else { return }
        engine.collapse()
        NSWorkspace.shared.open(url)
    }

    // MARK: View helpers

    /// "in 8 min", "now", "5 min left".
    func formattedRelative(for event: CalendarEvent, now: Date) -> String {
        CalendarPolicy.relativeLabel(for: event, now: now)
    }

    /// Timed events of today that have not ended.
    func remainingToday(now: Date) -> [CalendarEvent] {
        CalendarPolicy.remainingToday(events, now: now)
    }

    /// The next `limit` timed events that have not ended (today and tomorrow).
    func nextEvents(now: Date, limit: Int) -> [CalendarEvent] {
        Array(CalendarPolicy.upcoming(events, now: now).prefix(limit))
    }

    /// Days (start of day) among today and tomorrow that have at least one event.
    func daysWithEvents() -> Set<Date> {
        Set(events.map { Calendar.current.startOfDay(for: $0.start) })
    }

    // MARK: Debug

    /// Injects an event starting in 8 minutes (or just inside the lead time) with a Zoom link.
    func fakeUpcomingEvent() {
        let now = Date()
        let lead = settings.settings.eventLeadMinutes * 60
        let start = now.addingTimeInterval(min(8 * 60, max(30, lead - 30)))
        let zoom = URL(string: "https://zoom.us/j/1234567890")
        fakeEvents.append(CalendarEvent(
            id: "fake-\(UUID().uuidString)", title: "Design Review", start: start,
            end: start.addingTimeInterval(30 * 60), colorHex: "#FF9F0A", calendarID: Self.fakeCalendarID,
            location: "Zoom", url: zoom, meeting: zoom.map { MeetingLink(service: .zoom, url: $0) }))
        evaluate()
    }

    /// Screenshot mode: shows `demo` as the day's events (nothing is read from the calendar store).
    func injectDemoEvents(_ demo: [CalendarEvent]) {
        fakeEvents = demo
        evaluate()
    }

    func fakeTimeToLeave() {
        engine.present(.timeToLeave(title: "Lunch with Alex", minutes: 12), duration: Durations.timeToLeave)
        let s = settings.settings
        if s.plays(s.timeToLeaveSound) { sounds.play(.directions) }
    }
}
