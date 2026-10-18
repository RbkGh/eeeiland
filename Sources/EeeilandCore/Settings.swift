import Foundation

public enum DisplayChoice: String, CaseIterable, Sendable {
    case builtIn, main, all
}

public enum SettingsKey: String, CaseIterable {
    case enableHUD, enableNowPlaying, enableBattery, hoverDelay,
         lowBatteryThreshold, displayChoice, hideFromScreenCapture, launchAtLogin
}

public struct Settings: Equatable, Sendable {
    public var enableHUD = true
    public var enableNowPlaying = true
    public var enableBattery = true
    public var hoverDelay: TimeInterval = 0.3
    public var lowBatteryThreshold = 0.2
    public var displayChoice = DisplayChoice.builtIn
    public var hideFromScreenCapture = false
    public var launchAtLogin = false

    public init() {}

    public static func load(from defaults: UserDefaults) -> Settings {
        var s = Settings()
        s.enableHUD = defaults.object(forKey: SettingsKey.enableHUD.rawValue) as? Bool ?? s.enableHUD
        s.enableNowPlaying = defaults.object(forKey: SettingsKey.enableNowPlaying.rawValue) as? Bool ?? s.enableNowPlaying
        s.enableBattery = defaults.object(forKey: SettingsKey.enableBattery.rawValue) as? Bool ?? s.enableBattery
        if let delay = defaults.object(forKey: SettingsKey.hoverDelay.rawValue) as? Double, delay.isFinite {
            s.hoverDelay = min(max(delay, 0), 2)
        }
        if let threshold = defaults.object(forKey: SettingsKey.lowBatteryThreshold.rawValue) as? Double, threshold.isFinite {
            s.lowBatteryThreshold = min(max(threshold, 0.05), 0.5)
        }
        if let raw = defaults.string(forKey: SettingsKey.displayChoice.rawValue),
           let choice = DisplayChoice(rawValue: raw) {
            s.displayChoice = choice
        }
        s.hideFromScreenCapture = defaults.object(forKey: SettingsKey.hideFromScreenCapture.rawValue) as? Bool ?? s.hideFromScreenCapture
        s.launchAtLogin = defaults.object(forKey: SettingsKey.launchAtLogin.rawValue) as? Bool ?? s.launchAtLogin
        return s
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(enableHUD, forKey: SettingsKey.enableHUD.rawValue)
        defaults.set(enableNowPlaying, forKey: SettingsKey.enableNowPlaying.rawValue)
        defaults.set(enableBattery, forKey: SettingsKey.enableBattery.rawValue)
        defaults.set(hoverDelay, forKey: SettingsKey.hoverDelay.rawValue)
        defaults.set(lowBatteryThreshold, forKey: SettingsKey.lowBatteryThreshold.rawValue)
        defaults.set(displayChoice.rawValue, forKey: SettingsKey.displayChoice.rawValue)
        defaults.set(hideFromScreenCapture, forKey: SettingsKey.hideFromScreenCapture.rawValue)
        defaults.set(launchAtLogin, forKey: SettingsKey.launchAtLogin.rawValue)
    }
}
