import SwiftUI
import EeeilandCore

/// Routes each presentation case to its view. Owned by the integrator: feature work items add views
/// in their own files and this switch names them.
struct NotchContentView: View {
    let viewModel: NotchViewModel
    let services: AppServices

    var body: some View {
        let p = viewModel.presentation
        let notch = viewModel.notchSize
        if p.isExpanded {
            expandedView(p.expanded, notch: notch)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        } else {
            collapsedView(p.content, notch: notch)
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private func expandedView(_ activity: ExpandedActivity, notch: CGSize) -> some View {
        switch activity {
        case .nowPlaying:
            if let track = services.media.track {
                MediaExpandedView(track: track, media: services.media, notchHeight: notch.height)
            } else {
                HomeExpandedView(services: services, notchSize: notch)
            }
        case .calendar:
            CalendarExpandedView(services: services, notchSize: notch)
        case .home:
            HomeExpandedView(services: services, notchSize: notch)
        }
    }

    @ViewBuilder
    private func collapsedView(_ content: NotchContent, notch: CGSize) -> some View {
        switch content {
        case .idle, .quickPeek(.none), .live(.none):
            EmptyView()
        case .notification(let kind):
            notificationView(kind, notchWidth: notch.width)
        case .quickPeek(.playing):
            mediaCompact(.peek, notch: notch)
        case .live(.playing):
            mediaCompact(.compact, notch: notch)
        case .quickPeek(.calendar):
            CalendarPeekView(services: services, notchSize: notch)
        case .live(.calendar):
            CalendarCompactView(services: services, notchSize: notch)
        case .live(.locked):
            LockedActivityView(notchSize: notch)
        }
    }

    @ViewBuilder
    private func notificationView(_ kind: NotificationKind, notchWidth: CGFloat) -> some View {
        switch kind {
        case .volume, .brightness:
            HUDView(kind: kind, notchWidth: notchWidth)
        case .charging, .lowBattery, .lowPowerMode:
            BatteryNotificationView(kind: kind, notchWidth: notchWidth)
        case .deviceConnected, .deviceDisconnected, .deviceLowBattery:
            DeviceNotificationView(kind: kind, notchWidth: notchWidth)
        case .focus:
            FocusNotificationView(kind: kind, notchWidth: notchWidth)
        case .timeToLeave:
            TimeToLeaveNotificationView(kind: kind, notchWidth: notchWidth)
        case .unlocked, .keepAwake:
            SystemStateNotificationView(kind: kind, notchWidth: notchWidth)
        }
    }

    @ViewBuilder
    private func mediaCompact(_ style: MediaCompactView.Style, notch: CGSize) -> some View {
        if let track = services.media.track {
            MediaCompactView(track: track, notchSize: notch, style: style, waveform: services.waveform)
        }
    }
}
