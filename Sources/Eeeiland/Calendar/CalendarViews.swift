import SwiftUI
import EeeilandCore

// STUB views: owned by the Calendar/Weather work item.

/// `.live(.calendar)` collapsed: color dot + title in the left wing, "in 8 min" in the right wing.
struct CalendarCompactView: View {
    let services: AppServices
    let notchSize: CGSize
    var body: some View { EmptyView() }
}

/// `.quickPeek(.calendar)`: event title and time across both wings.
struct CalendarPeekView: View {
    let services: AppServices
    let notchSize: CGSize
    var body: some View { EmptyView() }
}

/// Expanded `.calendar`: today's remaining events with Join buttons.
struct CalendarExpandedView: View {
    let services: AppServices
    let notchSize: CGSize
    var body: some View { EmptyView() }
}

/// Expanded `.home`: date, next events and weather.
struct HomeExpandedView: View {
    let services: AppServices
    let notchSize: CGSize
    var body: some View { EmptyView() }
}

/// `.timeToLeave` notification.
struct TimeToLeaveNotificationView: View {
    let kind: NotificationKind
    let notchWidth: CGFloat
    var body: some View { EmptyView() }
}
