import Foundation

public enum NotificationKind: Equatable, Sendable {
    case charging(level: Double)
    case lowBattery(level: Double)
    case lowPowerMode
    case volume(level: Double, muted: Bool)
    case brightness(level: Double)
    case deviceConnected(BluetoothDevice)
    case deviceDisconnected(BluetoothDevice)
    /// A device's battery (any bud, or its single battery) dropped below the warning level.
    case deviceLowBattery(BluetoothDevice)
    /// A Focus mode turned on (`on == true`, `mode` is the new mode) or off (`mode` is the one that ended).
    case focus(FocusMode, on: Bool)
    /// Leave now to reach `title` on time; `minutes` is the travel time.
    case timeToLeave(title: String, minutes: Int)
    case unlocked
    case keepAwake(on: Bool)

    /// Volume and brightness HUDs: coalesce with each other and use the HUD duration.
    public var isHUD: Bool {
        switch self {
        case .volume, .brightness: true
        default: false
        }
    }
}

/// Persistent states. Several can be active at once; the engine shows one (see `IdleActivity`).
/// `.none` is kept for the M1 `setLiveActivity(.none)` shorthand and never appears as visible content.
public enum LiveActivity: Hashable, Sendable { case none, playing, calendar, locked }

public enum QuickPeek: Equatable, Sendable { case none, playing, calendar }

/// What the expanded notch shows.
public enum ExpandedActivity: String, Equatable, Sendable, CaseIterable {
    case home, nowPlaying, calendar
}

/// Which live activity wins when several are active (`.locked` always wins).
public enum IdleActivity: String, Equatable, Sendable, CaseIterable {
    case mostRecent, playing, calendar
}

public enum NotchContent: Equatable, Sendable {
    case idle
    case notification(NotificationKind)
    case quickPeek(QuickPeek)
    case live(LiveActivity)

    /// The expanded view this content opens; nil when it cannot expand.
    public var defaultExpanded: ExpandedActivity {
        switch self {
        case .live(.playing), .quickPeek(.playing): .nowPlaying
        case .live(.calendar), .quickPeek(.calendar): .calendar
        default: .home
        }
    }
}

public struct NotchPresentation: Equatable, Sendable {
    public var content: NotchContent
    public var isExpanded: Bool
    /// The expanded view. While collapsed it is always `content.defaultExpanded`, so collapsed
    /// presentations compare equal regardless of history.
    public var expanded: ExpandedActivity

    public init(content: NotchContent, isExpanded: Bool, expanded: ExpandedActivity? = nil) {
        self.content = content
        self.isExpanded = isExpanded
        self.expanded = isExpanded ? (expanded ?? content.defaultExpanded) : content.defaultExpanded
    }
}

public enum SwipeDirection: Sendable { case up, down, left, right }

public enum EngineAction: Equatable, Sendable { case skipNext, skipPrevious, expanded, collapsed, dismissed }
