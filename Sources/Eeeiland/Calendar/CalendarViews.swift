import SwiftUI
import EeeilandCore

/// Labels that depend on the clock re-render every 30 s.
private let labelRefresh: PeriodicTimelineSchedule = .periodic(from: .now, by: 30)

extension Color {
    /// A calendar color from "#RRGGBB"; the system accent when missing or malformed.
    init(calendarHex hex: String?) {
        if let hex, let c = HexColor.rgb(hex) {
            self.init(.sRGB, red: c.red, green: c.green, blue: c.blue)
        } else {
            self = .accentColor
        }
    }
}

private extension CalendarEvent {
    var color: Color { Color(calendarHex: colorHex) }

    /// "10:00 – 10:30".
    var timeRange: String {
        start < end ? (start..<end).formatted(.interval.hour().minute()) : start.formatted(date: .omitted, time: .shortened)
    }
}

// MARK: Collapsed

/// `.live(.calendar)` collapsed: color dot + title in the left wing, "in 8 min" in the right wing.
struct CalendarCompactView: View {
    let services: AppServices
    let notchSize: CGSize

    var body: some View {
        if let event = services.calendar.activityEvent {
            HStack(spacing: 0) {
                HStack(spacing: 5) {
                    Circle().fill(event.color).frame(width: 6, height: 6)
                    Text(event.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.leading, 10)
                .padding(.trailing, 4)
                .frame(maxWidth: .infinity)
                Spacer().frame(width: notchSize.width)
                TimelineView(labelRefresh) { context in
                    Text(services.calendar.formattedRelative(for: event, now: context.date))
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(event.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// `.quickPeek(.calendar)`: calendar glyph left, "Title · in 8 min" right.
struct CalendarPeekView: View {
    let services: AppServices
    let notchSize: CGSize

    var body: some View {
        if let event = services.calendar.activityEvent {
            HStack(spacing: 0) {
                Image(systemName: event.meeting == nil ? "calendar" : "video.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(event.color)
                    .frame(maxWidth: .infinity)
                Spacer().frame(width: notchSize.width)
                TimelineView(labelRefresh) { context in
                    MarqueeText(text: "\(event.title) · \(services.calendar.formattedRelative(for: event, now: context.date))")
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// `.timeToLeave` notification: car glyph left, "Leave now" + travel time right.
struct TimeToLeaveNotificationView: View {
    let kind: NotificationKind
    let notchWidth: CGFloat

    var body: some View {
        if case let .timeToLeave(title, minutes) = kind {
            HStack(spacing: 0) {
                Image(systemName: "car.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity)
                Spacer().frame(width: notchWidth)
                VStack(spacing: 0) {
                    Text("Leave now · \(CalendarPolicy.duration(minutes: minutes))")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                    Text(title)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: Expanded calendar

/// Expanded `.calendar`: today's remaining events with Join buttons.
struct CalendarExpandedView: View {
    let services: AppServices
    let notchSize: CGSize

    var body: some View {
        let calendar = services.calendar
        TimelineView(labelRefresh) { context in
            let now = context.date
            let today = calendar.remainingToday(now: now)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("Today")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    if !today.isEmpty {
                        Text(today.count == 1 ? "1 event" : "\(today.count) events")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                    Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.6))
                }
                if calendar.authorization != .granted && today.isEmpty {
                    GrantCalendarAccess(calendar: calendar)
                } else if today.isEmpty {
                    EmptyEvents(next: calendar.nextEvents(now: now, limit: 1).first)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 4) {
                            ForEach(today) { event in
                                EventRow(event: event, now: now, calendar: calendar, style: .full)
                            }
                        }
                    }
                }
            }
        }
        .padding(.top, notchSize.height + 6)
        .padding(.horizontal, 26)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct EventRow: View {
    enum Style { case full, compact }

    let event: CalendarEvent
    let now: Date
    let calendar: CalendarManager
    let style: Style
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Capsule()
                .fill(event.color)
                .frame(width: 3, height: style == .full ? 28 : 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.system(size: style == .full ? 12 : 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            if let meeting = event.meeting {
                JoinButton(meeting: meeting, compact: style == .compact) { calendar.join(event) }
            } else if style == .full {
                Text(calendar.formattedRelative(for: event, now: now))
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, style == .full ? 5 : 3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(hovering ? 0.12 : (style == .full ? 0.06 : 0)))
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { calendar.open(event) }
    }

    private var subtitle: String {
        var parts: [String] = []
        if style == .compact, !Calendar.current.isDate(event.start, inSameDayAs: now) { parts.append("Tomorrow") }
        parts.append(event.timeRange)
        if style == .full, let location = event.location, !location.contains("://") {
            parts.append(location)
        }
        return parts.joined(separator: " · ")
    }
}

private struct JoinButton: View {
    let meeting: MeetingLink
    let compact: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "video.fill").font(.system(size: 9, weight: .semibold))
                Text(compact ? "Join" : "Join \(meeting.serviceName)")
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.green.opacity(0.85)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct EmptyEvents: View {
    let next: CalendarEvent?

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(.white.opacity(0.5))
            Text("No more events today")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
            if let next {
                Text("Next: \(next.title) · \(next.start.formatted(.dateTime.weekday(.abbreviated).hour().minute()))")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct GrantCalendarAccess: View {
    let calendar: CalendarManager

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "calendar")
                .font(.system(size: 20))
                .foregroundStyle(.white.opacity(0.5))
            Button { calendar.requestAccess() } label: {
                Text("Grant Calendar access")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.white))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: Home

/// Expanded `.home`: date, week strip and weather on the left; next events on the right.
struct HomeExpandedView: View {
    let services: AppServices
    let notchSize: CGSize

    var body: some View {
        TimelineView(labelRefresh) { context in
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    DateHeader(now: context.date)
                    WeekStrip(now: context.date, busyDays: services.calendar.daysWithEvents())
                    WeatherSummary(weather: services.weather)
                }
                .frame(width: 214, alignment: .leading)
                UpNext(calendar: services.calendar, now: context.date)
            }
        }
        .padding(.top, notchSize.height + 6)
        .padding(.horizontal, 24)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct DateHeader: View {
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(now.formatted(.dateTime.weekday(.wide)))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.red)
            Text(now.formatted(.dateTime.month(.wide).day()))
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

private struct WeekStrip: View {
    let now: Date
    let busyDays: Set<Date>

    private var days: [Date] {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? cal.startOfDay(for: now)
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        let cal = Calendar.current
        HStack(spacing: 2) {
            ForEach(days, id: \.self) { day in
                let isToday = cal.isDate(day, inSameDayAs: now)
                VStack(spacing: 3) {
                    Text(day.formatted(.dateTime.weekday(.narrow)))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                    Text(day.formatted(.dateTime.day()))
                        .font(.system(size: 11, weight: isToday ? .bold : .medium).monospacedDigit())
                        .foregroundStyle(isToday ? .black : .white.opacity(0.85))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(isToday ? Color.white : Color.clear))
                    Circle()
                        .fill(Color.white.opacity(busyDays.contains(cal.startOfDay(for: day)) && !isToday ? 0.5 : 0))
                        .frame(width: 3, height: 3)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct WeatherSummary: View {
    let weather: WeatherManager

    var body: some View {
        if let w = weather.current {
            HStack(spacing: 8) {
                Image(systemName: WeatherCode.symbol(for: w.code, isDay: w.isDay))
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 20))
                    .frame(width: 26)
                Text(weather.formatted(w.temperature))
                    .font(.system(size: 20, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 1) {
                    Text("H:\(weather.formatted(w.high))  L:\(weather.formatted(w.low))")
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.8))
                    Text(w.locationName ?? WeatherCode.description(for: w.code))
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .lineLimit(1)
            }
            .help(WeatherCode.description(for: w.code))
        }
    }
}

private struct UpNext: View {
    let calendar: CalendarManager
    let now: Date

    var body: some View {
        let doneToday = calendar.remainingToday(now: now).isEmpty
        // Without events left today, a "No more events today" line takes one row's room.
        let next = calendar.nextEvents(now: now, limit: doneToday ? 2 : 3)
        VStack(alignment: .leading, spacing: 4) {
            Text("Up Next")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
                .padding(.leading, 4)
            if calendar.authorization != .granted && next.isEmpty {
                GrantCalendarAccess(calendar: calendar)
            } else if doneToday && next.isEmpty {
                Text("No more events today")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                if doneToday {
                    Text("No more events today")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.5))
                        .padding(.leading, 4)
                }
                ForEach(next) { event in
                    EventRow(event: event, now: now, calendar: calendar, style: .compact)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.08)))
    }
}
