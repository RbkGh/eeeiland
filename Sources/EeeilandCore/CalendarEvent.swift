import Foundation

/// A calendar event as the notch needs it (built from EventKit by the System layer).
public struct CalendarEvent: Equatable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    /// Calendar color as "#RRGGBB"; nil when unknown.
    public var colorHex: String?
    public var calendarID: String
    public var location: String?
    public var notes: String?
    public var url: URL?
    /// Online meeting link found in url/location/notes, if any.
    public var meeting: MeetingLink?
    /// EventKit's `eventIdentifier` (shared by every occurrence of a recurring event), used to open the
    /// event in Calendar. `id` is unique per occurrence.
    public var eventIdentifier: String?

    public init(id: String, title: String, start: Date, end: Date, isAllDay: Bool = false, colorHex: String? = nil,
                calendarID: String = "", location: String? = nil, notes: String? = nil, url: URL? = nil,
                meeting: MeetingLink? = nil, eventIdentifier: String? = nil) {
        self.id = id; self.title = title; self.start = start; self.end = end; self.isAllDay = isAllDay
        self.colorHex = colorHex; self.calendarID = calendarID; self.location = location; self.notes = notes
        self.url = url; self.meeting = meeting; self.eventIdentifier = eventIdentifier
    }
}

public struct MeetingLink: Equatable, Hashable, Sendable {
    public enum Service: String, Sendable, CaseIterable { case zoom, googleMeet, teams, webex, facetime, other }
    public var service: Service
    public var url: URL

    public init(service: Service, url: URL) { self.service = service; self.url = url }

    public var serviceName: String {
        switch service {
        case .zoom: "Zoom"
        case .googleMeet: "Google Meet"
        case .teams: "Teams"
        case .webex: "Webex"
        case .facetime: "FaceTime"
        case .other: "Meeting"
        }
    }
}

/// Authorization state of a privacy permission, independent of the framework that reports it.
public enum PermissionState: String, Equatable, Sendable { case notDetermined, granted, denied, restricted }
