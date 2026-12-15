import Foundation

/// When the `.calendar` live activity is shown and what it says. Pure: every date is passed in.
public enum CalendarPolicy {
    /// The interval during which `event` drives the activity: from `start - lead` until `start`,
    /// or until `end` with `duringEvents`. Nil for all-day events.
    public static func window(for event: CalendarEvent, leadMinutes: Double, duringEvents: Bool) -> Range<Date>? {
        guard !event.isAllDay else { return nil }
        let from = event.start.addingTimeInterval(-max(0, leadMinutes) * 60)
        let to = duringEvents ? max(event.end, event.start) : event.start
        return from < to ? from..<to : nil
    }

    /// The event the activity is about at `now`, if any. Upcoming events win over ongoing ones
    /// (earliest start first); among ongoing ones the most recently started wins.
    public static func activityEvent(in events: [CalendarEvent], now: Date, leadMinutes: Double,
                                     duringEvents: Bool) -> CalendarEvent? {
        let current = events.filter {
            window(for: $0, leadMinutes: leadMinutes, duringEvents: duringEvents)?.contains(now) == true
        }
        let upcoming = current.filter { $0.start > now }.sorted(by: earlierFirst)
        if let first = upcoming.first { return first }
        return current.sorted(by: earlierFirst).last
    }

    /// The next instant after `now` at which `activityEvent` may change (a window opens or closes),
    /// so the caller can schedule one timer exactly. Nil when nothing is pending.
    public static func nextChange(in events: [CalendarEvent], now: Date, leadMinutes: Double,
                                  duringEvents: Bool) -> Date? {
        events.compactMap { window(for: $0, leadMinutes: leadMinutes, duringEvents: duringEvents) }
            .flatMap { [$0.lowerBound, $0.upperBound] }
            .filter { $0 > now }
            .min()
    }

    /// Timed events that have not ended at `now`, sorted by start.
    public static func upcoming(_ events: [CalendarEvent], now: Date) -> [CalendarEvent] {
        events.filter { !$0.isAllDay && $0.end > now }.sorted(by: earlierFirst)
    }

    /// Timed events that have not ended and start before the end of `now`'s day.
    public static func remainingToday(_ events: [CalendarEvent], now: Date, calendar: Calendar = .current) -> [CalendarEvent] {
        let dayStart = calendar.startOfDay(for: now)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return [] }
        return upcoming(events, now: now).filter { $0.start < dayEnd }
    }

    /// "in 8 min", "in 1 h 5 min", "now" (first minute of the event), "5 min left", "ended".
    public static func relativeLabel(for event: CalendarEvent, now: Date) -> String {
        let untilStart = event.start.timeIntervalSince(now)
        if untilStart > 0 { return "in " + duration(minutes: Int((untilStart / 60).rounded(.up))) }
        if now >= event.end { return "ended" }
        if -untilStart < 60 { return "now" }
        return duration(minutes: Int((event.end.timeIntervalSince(now) / 60).rounded(.up))) + " left"
    }

    /// "8 min", "1 h", "1 h 5 min".
    public static func duration(minutes: Int) -> String {
        let m = max(0, minutes)
        if m < 60 { return "\(m) min" }
        let h = m / 60, r = m % 60
        return r == 0 ? "\(h) h" : "\(h) h \(r) min"
    }

    /// The next top of the hour strictly after `now` (for the hourly chime).
    public static func nextHour(after now: Date, calendar: Calendar = .current) -> Date {
        calendar.nextDate(after: now, matching: DateComponents(minute: 0, second: 0), matchingPolicy: .nextTime)
            ?? now.addingTimeInterval(3600)
    }

    private static func earlierFirst(_ a: CalendarEvent, _ b: CalendarEvent) -> Bool {
        (a.start, a.end, a.id) < (b.start, b.end, b.id)
    }
}
