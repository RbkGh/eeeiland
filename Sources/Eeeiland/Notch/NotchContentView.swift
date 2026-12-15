import SwiftUI
import EeeilandCore

/// Routes each presentation case to its view. Owned by the integrator: feature work items add views
/// in their own files and this switch names them. Each content kind has its own identity so
/// switching between kinds cross-fades (blur + scale, delayed until the shape has grown).
struct NotchContentView: View {
    let viewModel: NotchViewModel
    let services: AppServices

    var body: some View {
        let p = viewModel.presentation
        let notch = viewModel.notchSize
        ZStack(alignment: .top) {
            Group {
                if p.isExpanded {
                    expandedView(p.expanded, notch: notch)
                } else {
                    collapsedView(p.content, notch: notch)
                }
            }
            .id(Self.identity(p))
            .transition(.notchContent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Changes only when a different kind of content shows (not when e.g. the volume level changes).
    private static func identity(_ p: NotchPresentation) -> String {
        if p.isExpanded { return "expanded.\(p.expanded.rawValue)" }
        switch p.content {
        case .idle, .quickPeek(.none), .live(.none): return "idle"
        case .quickPeek(.playing): return "peek.playing"
        case .quickPeek(.calendar): return "peek.calendar"
        case .live(.playing): return "live.playing"
        case .live(.calendar): return "live.calendar"
        case .live(.locked): return "live.locked"
        case .notification(let kind):
            switch kind {
            case .volume, .brightness: return "hud"
            case .charging: return "battery.charging"
            case .lowBattery: return "battery.low"
            case .lowPowerMode: return "battery.lowPower"
            case .deviceConnected(let d): return "device.connected.\(d.address)"
            case .deviceDisconnected(let d): return "device.disconnected.\(d.address)"
            case .deviceLowBattery(let d): return "device.low.\(d.address)"
            case .focus(let mode, let on): return "focus.\(mode.identifier).\(on)"
            case .timeToLeave: return "timeToLeave"
            case .unlocked: return "unlocked"
            case .keepAwake(let on): return "keepAwake.\(on)"
            }
        }
    }

    private var settings: EeeilandCore.Settings { services.settings.settings }

    @ViewBuilder
    private func expandedView(_ activity: ExpandedActivity, notch: CGSize) -> some View {
        switch activity {
        case .nowPlaying:
            if let track = services.media.track {
                MediaExpandedView(track: track, media: services.media, waveform: services.waveform,
                                  settings: settings, notchHeight: notch.height)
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
            Color.clear
        case .notification(let kind):
            notificationView(kind, notchWidth: notch.width)
                .frame(height: notch.height)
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
            HUDView(kind: kind, notchWidth: notchWidth, style: settings.hudStyle,
                    showPercentage: settings.hudShowPercentage,
                    outputKind: settings.hudOutputDeviceGlyph ? services.hud.outputKind : nil)
        case .charging, .lowBattery, .lowPowerMode:
            BatteryNotificationView(kind: kind, notchWidth: notchWidth, showPercentage: settings.batteryShowPercentage)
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
            let focus = settings.focusReplacesWaveform ? services.focus.current?.symbol : nil
            MediaCompactView(track: track, notchSize: notch, style: style, waveform: services.waveform,
                             colorStyle: settings.mediaColorStyle, focusSymbol: focus)
                .frame(height: notch.height)
        }
    }
}
