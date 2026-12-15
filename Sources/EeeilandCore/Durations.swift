import Foundation

public enum Durations {
    public static let hud: TimeInterval = 1.5
    public static let battery: TimeInterval = 2.5
    public static let quickPeek: TimeInterval = 2
    public static let mediaIdle: TimeInterval = 5
    public static let hoverDelay: TimeInterval = 0.3
    public static let hoverCollapse: TimeInterval = 0.2
    public static let appleScriptPoll: TimeInterval = 1
    public static let helperFirstInfo: TimeInterval = 3
    public static let deviceConnected: TimeInterval = 3
    public static let deviceDisconnected: TimeInterval = 2
    public static let deviceBatteryWait: TimeInterval = 2
    public static let deviceBatteryPoll: TimeInterval = 0.5
    public static let deviceFlapHold: TimeInterval = 3
    public static let waveformGrace: TimeInterval = 2
    public static let waveformFrame: TimeInterval = 1.0 / 30
    /// Continuous exact silence from the tap after which the bars fall back to simulated.
    public static let waveformSilence: TimeInterval = 3
    public static let focus: TimeInterval = 2.5
    public static let timeToLeave: TimeInterval = 6
    public static let unlocked: TimeInterval = 1.2
    public static let keepAwake: TimeInterval = 1.5
    public static let deviceLowBattery: TimeInterval = 3
    public static let calendarPeek: TimeInterval = 4
}
