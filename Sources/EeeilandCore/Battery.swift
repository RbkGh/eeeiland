import Foundation

public struct BatteryState: Equatable, Sendable {
    public var level: Double
    public var isCharging: Bool
    public var isPluggedIn: Bool
    public var hasBattery: Bool

    public init(level: Double, isCharging: Bool, isPluggedIn: Bool, hasBattery: Bool) {
        self.level = level
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.hasBattery = hasBattery
    }
}

/// Turns raw battery and Low Power Mode readings into at most one notification per event.
public struct BatteryMonitor {
    public var threshold: Double
    private var previous: BatteryState?
    private var lowBatteryFired = false
    private var lowPowerEnabled = false

    public init(threshold: Double = 0.2) {
        self.threshold = threshold
    }

    public mutating func update(_ state: BatteryState) -> NotificationKind? {
        defer { previous = state }
        guard let prev = previous, state.hasBattery else { return nil }

        if state.isPluggedIn {
            lowBatteryFired = false
            return prev.isPluggedIn ? nil : .charging(level: state.level)
        }

        guard prev.level >= threshold, state.level < threshold, !lowBatteryFired else { return nil }
        lowBatteryFired = true
        return .lowBattery(level: state.level)
    }

    public mutating func lowPowerModeChanged(_ enabled: Bool) -> NotificationKind? {
        defer { lowPowerEnabled = enabled }
        return enabled && !lowPowerEnabled ? .lowPowerMode : nil
    }
}
