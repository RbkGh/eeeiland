import SwiftUI
import EeeilandCore

// STUB views: owned by the Focus/Lock/Sounds work item.

/// `.focus(mode, on)` notification.
struct FocusNotificationView: View {
    let kind: NotificationKind
    let notchWidth: CGFloat
    var body: some View { EmptyView() }
}

/// `.live(.locked)`: lock glyph in the left wing.
struct LockedActivityView: View {
    let notchSize: CGSize
    var body: some View { EmptyView() }
}

/// `.unlocked` and `.keepAwake(on)` notifications.
struct SystemStateNotificationView: View {
    let kind: NotificationKind
    let notchWidth: CGFloat
    var body: some View { EmptyView() }
}
