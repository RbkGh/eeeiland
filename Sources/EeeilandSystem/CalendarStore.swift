import Foundation
import EventKit
import CoreGraphics
import EeeilandCore
import os

public struct CalendarInfo: Equatable, Sendable {
    public let id: String
    public let title: String
    public let colorHex: String?
    /// The account the calendar belongs to (iCloud, Google, …).
    public let source: String?
}

public protocol CalendarStoring: AnyObject {
    /// Called on the main queue when the store's contents change.
    var onChange: (() -> Void)? { get set }
    func authorization() -> PermissionState
    /// Prompts for full access when not determined; completion on the main queue.
    func requestAccess(_ completion: @escaping (PermissionState) -> Void)
    func calendars() -> [CalendarInfo]
    /// Events overlapping `start..<end`, without excluded calendars, cancelled events and events the user declined.
    func events(from start: Date, to end: Date, excludingCalendars excluded: Set<String>) -> [CalendarEvent]
    func start()
    func stop()
}

public final class CalendarStore: CalendarStoring {
    public var onChange: (() -> Void)?

    private let store = EKEventStore()
    private var observer: NSObjectProtocol?
    private let log = Logger(subsystem: "com.eeeiland.app", category: "CalendarStore")

    public init() {}

    deinit { stop() }

    public func authorization() -> PermissionState {
        Self.state(EKEventStore.authorizationStatus(for: .event))
    }

    static func state(_ status: EKAuthorizationStatus) -> PermissionState {
        switch status {
        case .fullAccess: return .granted
        case .writeOnly, .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .denied
        }
    }

    public func requestAccess(_ completion: @escaping (PermissionState) -> Void) {
        store.requestFullAccessToEvents { [weak self] granted, error in
            if let error { self?.log.error("Calendar access request failed: \(error.localizedDescription, privacy: .public)") }
            let state = granted ? PermissionState.granted : Self.state(EKEventStore.authorizationStatus(for: .event))
            DispatchQueue.main.async {
                // A fresh grant needs the store to reload its sources before queries return events.
                if granted { self?.store.reset() }
                completion(state)
            }
        }
    }

    public func calendars() -> [CalendarInfo] {
        guard authorization() == .granted else { return [] }
        return store.calendars(for: .event).map {
            CalendarInfo(id: $0.calendarIdentifier, title: $0.title, colorHex: Self.hex($0.cgColor),
                         source: $0.source?.title)
        }
    }

    public func events(from start: Date, to end: Date, excludingCalendars excluded: Set<String>) -> [CalendarEvent] {
        guard authorization() == .granted else { return [] }
        let calendars = store.calendars(for: .event).filter { !excluded.contains($0.calendarIdentifier) }
        guard !calendars.isEmpty else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: calendars)
        return store.events(matching: predicate).compactMap(convert).sorted { $0.start < $1.start }
    }

    private func convert(_ e: EKEvent) -> CalendarEvent? {
        if e.status == .canceled { return nil }
        if let me = e.attendees?.first(where: { $0.isCurrentUser }), me.participantStatus == .declined { return nil }
        // `startDate`/`endDate` are implicitly unwrapped in the SDK; guard against nil anyway.
        let startDate: Date? = e.startDate, endDate: Date? = e.endDate
        guard let start = startDate else { return nil }
        let end = endDate ?? start
        let eventID: String? = e.eventIdentifier
        let base = eventID ?? e.calendarItemIdentifier
        let title: String? = e.title
        let calendar: EKCalendar? = e.calendar
        let location = e.location?.trimmingCharacters(in: .whitespacesAndNewlines)
        let notes = e.notes
        return CalendarEvent(
            // Occurrences of a recurring event share `eventIdentifier`; the start makes the id unique.
            id: "\(base)@\(Int(start.timeIntervalSince1970))",
            title: (title?.isEmpty == false ? title : nil) ?? "Untitled",
            start: start, end: end, isAllDay: e.isAllDay,
            colorHex: Self.hex(calendar?.cgColor), calendarID: calendar?.calendarIdentifier ?? "",
            location: location?.isEmpty == false ? location : nil, notes: notes, url: e.url,
            meeting: MeetingLinkDetector.detect(url: e.url, location: location, notes: notes),
            eventIdentifier: eventID)
    }

    static func hex(_ color: CGColor?) -> String? {
        guard let color, let srgb = CGColorSpace(name: CGColorSpace.sRGB),
              let converted = color.converted(to: srgb, intent: .defaultIntent, options: nil),
              let c = converted.components, c.count >= 3 else { return nil }
        return HexColor.string(red: Double(c[0]), green: Double(c[1]), blue: Double(c[2]))
    }

    public func start() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store,
                                                          queue: .main) { [weak self] _ in
            self?.onChange?()
        }
    }

    public func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }
}
