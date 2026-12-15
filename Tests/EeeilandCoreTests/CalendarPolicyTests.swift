import Testing
import Foundation
@testable import EeeilandCore

struct CalendarPolicyTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    func at(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }
    func event(_ id: String, start: Double, end: Double, allDay: Bool = false) -> CalendarEvent {
        CalendarEvent(id: id, title: id, start: at(start), end: at(end), isAllDay: allDay)
    }

    @Test func activeFromLeadUntilStart() {
        let e = [event("a", start: 30, end: 60)]
        #expect(CalendarPolicy.activityEvent(in: e, now: at(19), leadMinutes: 10, duringEvents: false) == nil)
        #expect(CalendarPolicy.activityEvent(in: e, now: at(20), leadMinutes: 10, duringEvents: false)?.id == "a")
        #expect(CalendarPolicy.activityEvent(in: e, now: at(29.9), leadMinutes: 10, duringEvents: false)?.id == "a")
        #expect(CalendarPolicy.activityEvent(in: e, now: at(30), leadMinutes: 10, duringEvents: false) == nil)
    }

    @Test func duringEventsExtendsToEnd() {
        let e = [event("a", start: 30, end: 60)]
        #expect(CalendarPolicy.activityEvent(in: e, now: at(45), leadMinutes: 10, duringEvents: true)?.id == "a")
        #expect(CalendarPolicy.activityEvent(in: e, now: at(60), leadMinutes: 10, duringEvents: true) == nil)
    }

    @Test func allDayAndEndedIgnored() {
        let e = [event("d", start: 0, end: 24 * 60, allDay: true), event("old", start: -60, end: -30)]
        #expect(CalendarPolicy.activityEvent(in: e, now: at(5), leadMinutes: 10, duringEvents: true) == nil)
        #expect(CalendarPolicy.upcoming(e, now: at(5)).isEmpty)
    }

    @Test func upcomingBeatsOngoing() {
        let e = [event("ongoing", start: 0, end: 60), event("next", start: 15, end: 30), event("later", start: 20, end: 40)]
        #expect(CalendarPolicy.activityEvent(in: e, now: at(10), leadMinutes: 10, duringEvents: true)?.id == "next")
        #expect(CalendarPolicy.activityEvent(in: e, now: at(5), leadMinutes: 10, duringEvents: true)?.id == "next")
        #expect(CalendarPolicy.activityEvent(in: e, now: at(2), leadMinutes: 10, duringEvents: true)?.id == "ongoing")
        // At 25 both "ongoing" and "next" run and "later" is upcoming.
        #expect(CalendarPolicy.activityEvent(in: e, now: at(17), leadMinutes: 10, duringEvents: true)?.id == "later")
        #expect(CalendarPolicy.activityEvent(in: e, now: at(25), leadMinutes: 10, duringEvents: true)?.id == "later")
        #expect(CalendarPolicy.activityEvent(in: e, now: at(35), leadMinutes: 10, duringEvents: true)?.id == "later")
        #expect(CalendarPolicy.activityEvent(in: e, now: at(45), leadMinutes: 10, duringEvents: true)?.id == "ongoing")
    }

    @Test func nextChange() {
        let e = [event("a", start: 30, end: 60), event("b", start: 90, end: 100)]
        #expect(CalendarPolicy.nextChange(in: e, now: at(0), leadMinutes: 10, duringEvents: false) == at(20))
        #expect(CalendarPolicy.nextChange(in: e, now: at(20), leadMinutes: 10, duringEvents: false) == at(30))
        #expect(CalendarPolicy.nextChange(in: e, now: at(30), leadMinutes: 10, duringEvents: false) == at(80))
        #expect(CalendarPolicy.nextChange(in: e, now: at(30), leadMinutes: 10, duringEvents: true) == at(60))
        #expect(CalendarPolicy.nextChange(in: e, now: at(95), leadMinutes: 10, duringEvents: false) == nil)
    }

    @Test func relativeLabels() {
        let e = event("a", start: 65, end: 125)
        #expect(CalendarPolicy.relativeLabel(for: e, now: at(57)) == "in 8 min")
        #expect(CalendarPolicy.relativeLabel(for: e, now: at(57.5)) == "in 8 min")
        #expect(CalendarPolicy.relativeLabel(for: e, now: at(64.9)) == "in 1 min")
        #expect(CalendarPolicy.relativeLabel(for: e, now: at(0)) == "in 1 h 5 min")
        #expect(CalendarPolicy.relativeLabel(for: e, now: at(5)) == "in 1 h")
        #expect(CalendarPolicy.relativeLabel(for: e, now: at(65)) == "now")
        #expect(CalendarPolicy.relativeLabel(for: e, now: at(120)) == "5 min left")
        #expect(CalendarPolicy.relativeLabel(for: e, now: at(125)) == "ended")
    }

    @Test func remainingToday() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let midnight = cal.startOfDay(for: t0)
        let events = [
            CalendarEvent(id: "done", title: "", start: midnight.addingTimeInterval(3600), end: midnight.addingTimeInterval(7200)),
            CalendarEvent(id: "today", title: "", start: midnight.addingTimeInterval(20 * 3600), end: midnight.addingTimeInterval(21 * 3600)),
            CalendarEvent(id: "tomorrow", title: "", start: midnight.addingTimeInterval(26 * 3600), end: midnight.addingTimeInterval(27 * 3600)),
        ]
        let ids = CalendarPolicy.remainingToday(events, now: midnight.addingTimeInterval(3 * 3600), calendar: cal).map(\.id)
        #expect(ids == ["today"])
    }

    @Test func nextHour() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let d = cal.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 9, minute: 59, second: 30))!
        let exact = cal.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 10))!
        #expect(CalendarPolicy.nextHour(after: d, calendar: cal) == exact)
        #expect(CalendarPolicy.nextHour(after: exact, calendar: cal) == exact.addingTimeInterval(3600))
    }
}

struct TimeToLeavePolicyTests {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func firesOnceAtLeaveTime() {
        var p = TimeToLeavePolicy()
        let travel: TimeInterval = 12 * 60
        // leave at start - 12 min - 5 min
        #expect(p.evaluate(eventID: "e", start: start, travel: travel, bufferMinutes: 5,
                           now: start.addingTimeInterval(-18 * 60)) == nil)
        #expect(p.evaluate(eventID: "e", start: start, travel: travel, bufferMinutes: 5,
                           now: start.addingTimeInterval(-17 * 60)) == 12)
        #expect(p.evaluate(eventID: "e", start: start, travel: travel, bufferMinutes: 5,
                           now: start.addingTimeInterval(-16 * 60)) == nil)
    }

    @Test func notAfterStart() {
        var p = TimeToLeavePolicy()
        #expect(p.evaluate(eventID: "e", start: start, travel: 60, bufferMinutes: 0, now: start) == nil)
    }

    @Test func minutesRoundUp() {
        #expect(TimeToLeavePolicy.minutes(for: 61) == 2)
        #expect(TimeToLeavePolicy.minutes(for: 0) == 1)
    }

    @Test func checkWindowAndRetain() {
        #expect(TimeToLeavePolicy.shouldCheck(start: start, now: start.addingTimeInterval(-3600)))
        #expect(!TimeToLeavePolicy.shouldCheck(start: start, now: start.addingTimeInterval(-3601)))
        #expect(!TimeToLeavePolicy.shouldCheck(start: start, now: start))
        var p = TimeToLeavePolicy()
        _ = p.evaluate(eventID: "a", start: start, travel: 600, bufferMinutes: 0, now: start.addingTimeInterval(-60))
        _ = p.evaluate(eventID: "b", start: start, travel: 600, bufferMinutes: 0, now: start.addingTimeInterval(-60))
        p.retain(only: ["b"])
        #expect(p.notified == ["b"])
    }
}

struct HexColorTests {
    @Test func roundTrip() {
        let c = HexColor.rgb("#FF8000")
        #expect(c?.red == 1 && c?.blue == 0)
        #expect(HexColor.string(red: 1, green: 128.0 / 255, blue: 0) == "#FF8000")
        #expect(HexColor.rgb("nope") == nil)
        #expect(HexColor.rgb("00FF00")?.green == 1)
    }
}
