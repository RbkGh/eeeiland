import Foundation

public enum NotificationKind: Equatable, Sendable {
    case charging(level: Double)
    case lowBattery(level: Double)
    case lowPowerMode
    case volume(level: Double, muted: Bool)
    case brightness(level: Double)
    case deviceConnected(BluetoothDevice)
    case deviceDisconnected(BluetoothDevice)
}

public enum LiveActivity: Equatable, Sendable { case none, playing }

public enum QuickPeek: Equatable, Sendable { case none, playing }

public enum NotchContent: Equatable, Sendable {
    case idle
    case notification(NotificationKind)
    case quickPeek(QuickPeek)
    case live(LiveActivity)
}

public struct NotchPresentation: Equatable, Sendable {
    public var content: NotchContent
    public var isExpanded: Bool

    public init(content: NotchContent, isExpanded: Bool) {
        self.content = content
        self.isExpanded = isExpanded
    }
}

public enum SwipeDirection: Sendable { case up, down, left, right }

public enum EngineAction: Equatable, Sendable { case skipNext, skipPrevious }
