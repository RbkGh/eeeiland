import Foundation

/// Decides when to say "leave now" for an event with a location. Fires at most once per event id.
public struct TimeToLeavePolicy: Equatable, Sendable {
    /// Events starting within this interval are checked.
    public static let lookahead: TimeInterval = 60 * 60

    public private(set) var notified: Set<String> = []

    public init() {}

    /// Whether an event starting at `start` should have its travel time estimated at `now`.
    public static func shouldCheck(start: Date, now: Date) -> Bool {
        let until = start.timeIntervalSince(now)
        return until > 0 && until <= lookahead
    }

    /// The moment to leave: `start - travel - buffer`.
    public static func leaveDate(start: Date, travel: TimeInterval, bufferMinutes: Double) -> Date {
        start.addingTimeInterval(-max(0, travel) - max(0, bufferMinutes) * 60)
    }

    /// Travel time shown in the notification, in whole minutes (at least 1).
    public static func minutes(for travel: TimeInterval) -> Int {
        max(1, Int((max(0, travel) / 60).rounded(.up)))
    }

    /// Returns the minutes to show when the notification should fire now, recording the event as notified.
    public mutating func evaluate(eventID: String, start: Date, travel: TimeInterval, bufferMinutes: Double,
                                  now: Date) -> Int? {
        guard !notified.contains(eventID), now < start,
              Self.leaveDate(start: start, travel: travel, bufferMinutes: bufferMinutes) <= now else { return nil }
        notified.insert(eventID)
        return Self.minutes(for: travel)
    }

    /// Drops ids not in `ids` (events that are gone) so the set stays small.
    public mutating func retain(only ids: Set<String>) {
        notified.formIntersection(ids)
    }
}
