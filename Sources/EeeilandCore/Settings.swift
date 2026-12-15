import Foundation

public enum DisplayChoice: String, CaseIterable, Sendable {
    case builtIn, main, all
}

public enum HUDStyle: String, CaseIterable, Sendable { case white, accent, tinted }
public enum MediaColorStyle: String, CaseIterable, Sendable { case colored, mono }
public enum ExpandedBackground: String, CaseIterable, Sendable { case black, glass }
public enum TransportType: String, CaseIterable, Sendable { case drive, walk, transit }
public enum CalendarApp: String, CaseIterable, Sendable { case calendar, fantastical, notion }
public enum TemperatureUnit: String, CaseIterable, Sendable { case auto, celsius, fahrenheit }

public enum SettingsKey: String, CaseIterable {
    // M1/M2
    case enableHUD, enableNowPlaying, enableBattery, hoverDelay,
         lowBatteryThreshold, displayChoice, hideFromScreenCapture, launchAtLogin,
         enableLiveWaveform, enableDeviceNotifications
    // General & gestures
    case expandOnHover, expandIdle, idleActivity, swipeToSkip, swipeToDismiss, hapticFeedback, hideMenuBarIcon
    // Display
    case hideInFullscreen, hideWhileGaming, forceSimulatedNotch, pillWidthOffset, pillHeightOffset,
         contrastOutline, expandedBackground
    // HUD
    case hudStyle, hudShowPercentage, hudDuration, hudOutputDeviceGlyph, volumeFeedbackSound
    // Battery
    case batteryShowPercentage, notifyLowPowerMode
    // Connectivity
    case deviceLowBatteryWarning
    // Focus
    case enableFocus, focusReplacesWaveform
    // Now Playing
    case peekOnMediaChange, mediaIdleDuration, hideWhileSourceActive, mediaColorStyle, artworkFlip,
         showExtraControls
    // Calendar & weather
    case enableCalendar, eventLeadMinutes, activityDuringEvents, timeToLeave, transportType,
         leaveBufferMinutes, calendarApp, excludedCalendarIDs, enableWeather, temperatureUnit, weatherCity
    // Lock screen
    case enableLockScreen, lockScreenWidgets, lockWidgetNowPlaying, lockWidgetBattery, lockWidgetDevices,
         lockWidgetCalendar, lockWidgetWeather, lockWidgetFocus, keepAwake
    // Sounds
    case soundsEnabled, lockSounds, lowBatterySound, deviceLowBatterySound, sleepFocusSound, eventSound,
         timeToLeaveSound, hourlyChime
    // Onboarding
    case hasCompletedOnboarding
}

public struct Settings: Equatable, Sendable {
    // M1/M2
    public var enableHUD = true
    public var enableNowPlaying = true
    public var enableBattery = true
    public var hoverDelay: TimeInterval = 0.3
    public var lowBatteryThreshold = 0.2
    public var displayChoice = DisplayChoice.builtIn
    public var hideFromScreenCapture = false
    public var launchAtLogin = false
    public var enableLiveWaveform = true
    public var enableDeviceNotifications = true

    // General & gestures
    public var expandOnHover = true
    public var expandIdle = true
    public var idleActivity = IdleActivity.mostRecent
    public var swipeToSkip = true
    public var swipeToDismiss = true
    public var hapticFeedback = true
    public var hideMenuBarIcon = false

    // Display
    public var hideInFullscreen = true
    public var hideWhileGaming = false
    public var forceSimulatedNotch = false
    public var pillWidthOffset: Double = 0
    public var pillHeightOffset: Double = 0
    public var contrastOutline = false
    public var expandedBackground = ExpandedBackground.black

    // HUD
    public var hudStyle = HUDStyle.white
    public var hudShowPercentage = false
    public var hudDuration: TimeInterval = 1.5
    public var hudOutputDeviceGlyph = true
    public var volumeFeedbackSound = true

    // Battery
    public var batteryShowPercentage = true
    public var notifyLowPowerMode = true

    // Connectivity
    public var deviceLowBatteryWarning = true

    // Focus
    public var enableFocus = true
    public var focusReplacesWaveform = false

    // Now Playing
    public var peekOnMediaChange = true
    public var mediaIdleDuration: TimeInterval = 5
    public var hideWhileSourceActive = false
    public var mediaColorStyle = MediaColorStyle.colored
    public var artworkFlip = true
    public var showExtraControls = true

    // Calendar & weather
    public var enableCalendar = true
    public var eventLeadMinutes: Double = 10
    public var activityDuringEvents = false
    public var timeToLeave = true
    public var transportType = TransportType.drive
    public var leaveBufferMinutes: Double = 5
    public var calendarApp = CalendarApp.calendar
    public var excludedCalendarIDs: [String] = []
    public var enableWeather = true
    public var temperatureUnit = TemperatureUnit.auto
    public var weatherCity = ""

    // Lock screen
    public var enableLockScreen = true
    public var lockScreenWidgets = true
    public var lockWidgetNowPlaying = true
    public var lockWidgetBattery = true
    public var lockWidgetDevices = true
    public var lockWidgetCalendar = true
    public var lockWidgetWeather = true
    public var lockWidgetFocus = true
    public var keepAwake = false

    // Sounds
    public var soundsEnabled = true
    public var lockSounds = false
    public var lowBatterySound = true
    public var deviceLowBatterySound = false
    public var sleepFocusSound = true
    public var eventSound = true
    public var timeToLeaveSound = true
    public var hourlyChime = false

    // Onboarding
    public var hasCompletedOnboarding = false

    public init() {}

    public static func load(from defaults: UserDefaults) -> Settings {
        var s = Settings()
        for field in fields { field.load(&s, defaults) }
        return s
    }

    public func save(to defaults: UserDefaults) {
        for field in Self.fields { field.save(self, defaults) }
    }

    /// Whether a sound category may play (master switch plus its own toggle).
    public func plays(_ toggle: Bool) -> Bool { soundsEnabled && toggle }

    // MARK: Field table

    private struct Field {
        let load: (inout Settings, UserDefaults) -> Void
        let save: (Settings, UserDefaults) -> Void
    }

    private static func bool(_ key: SettingsKey, _ kp: WritableKeyPath<Settings, Bool>) -> Field {
        Field(load: { s, d in if let v = d.object(forKey: key.rawValue) as? Bool { s[keyPath: kp] = v } },
              save: { s, d in d.set(s[keyPath: kp], forKey: key.rawValue) })
    }

    /// Non-finite values keep the default; finite ones are clamped to `range`.
    private static func double(_ key: SettingsKey, _ kp: WritableKeyPath<Settings, Double>,
                               _ range: ClosedRange<Double>) -> Field {
        Field(load: { s, d in
            if let v = d.object(forKey: key.rawValue) as? Double, v.isFinite {
                s[keyPath: kp] = min(max(v, range.lowerBound), range.upperBound)
            }
        }, save: { s, d in d.set(s[keyPath: kp], forKey: key.rawValue) })
    }

    private static func choice<E: RawRepresentable>(_ key: SettingsKey, _ kp: WritableKeyPath<Settings, E>) -> Field
    where E.RawValue == String {
        Field(load: { s, d in
            if let raw = d.string(forKey: key.rawValue), let v = E(rawValue: raw) { s[keyPath: kp] = v }
        }, save: { s, d in d.set(s[keyPath: kp].rawValue, forKey: key.rawValue) })
    }

    private static func string(_ key: SettingsKey, _ kp: WritableKeyPath<Settings, String>) -> Field {
        Field(load: { s, d in if let v = d.string(forKey: key.rawValue) { s[keyPath: kp] = v } },
              save: { s, d in d.set(s[keyPath: kp], forKey: key.rawValue) })
    }

    private static func strings(_ key: SettingsKey, _ kp: WritableKeyPath<Settings, [String]>) -> Field {
        Field(load: { s, d in if let v = d.stringArray(forKey: key.rawValue) { s[keyPath: kp] = v } },
              save: { s, d in d.set(s[keyPath: kp], forKey: key.rawValue) })
    }

    nonisolated(unsafe) private static let fields: [Field] = [
        bool(.enableHUD, \.enableHUD),
        bool(.enableNowPlaying, \.enableNowPlaying),
        bool(.enableBattery, \.enableBattery),
        double(.hoverDelay, \.hoverDelay, 0...2),
        double(.lowBatteryThreshold, \.lowBatteryThreshold, 0.05...0.5),
        choice(.displayChoice, \.displayChoice),
        bool(.hideFromScreenCapture, \.hideFromScreenCapture),
        bool(.launchAtLogin, \.launchAtLogin),
        bool(.enableLiveWaveform, \.enableLiveWaveform),
        bool(.enableDeviceNotifications, \.enableDeviceNotifications),

        bool(.expandOnHover, \.expandOnHover),
        bool(.expandIdle, \.expandIdle),
        choice(.idleActivity, \.idleActivity),
        bool(.swipeToSkip, \.swipeToSkip),
        bool(.swipeToDismiss, \.swipeToDismiss),
        bool(.hapticFeedback, \.hapticFeedback),
        bool(.hideMenuBarIcon, \.hideMenuBarIcon),

        bool(.hideInFullscreen, \.hideInFullscreen),
        bool(.hideWhileGaming, \.hideWhileGaming),
        bool(.forceSimulatedNotch, \.forceSimulatedNotch),
        double(.pillWidthOffset, \.pillWidthOffset, -60...120),
        double(.pillHeightOffset, \.pillHeightOffset, -8...12),
        bool(.contrastOutline, \.contrastOutline),
        choice(.expandedBackground, \.expandedBackground),

        choice(.hudStyle, \.hudStyle),
        bool(.hudShowPercentage, \.hudShowPercentage),
        double(.hudDuration, \.hudDuration, 0.5...5),
        bool(.hudOutputDeviceGlyph, \.hudOutputDeviceGlyph),
        bool(.volumeFeedbackSound, \.volumeFeedbackSound),

        bool(.batteryShowPercentage, \.batteryShowPercentage),
        bool(.notifyLowPowerMode, \.notifyLowPowerMode),

        bool(.deviceLowBatteryWarning, \.deviceLowBatteryWarning),

        bool(.enableFocus, \.enableFocus),
        bool(.focusReplacesWaveform, \.focusReplacesWaveform),

        bool(.peekOnMediaChange, \.peekOnMediaChange),
        double(.mediaIdleDuration, \.mediaIdleDuration, 1...60),
        bool(.hideWhileSourceActive, \.hideWhileSourceActive),
        choice(.mediaColorStyle, \.mediaColorStyle),
        bool(.artworkFlip, \.artworkFlip),
        bool(.showExtraControls, \.showExtraControls),

        bool(.enableCalendar, \.enableCalendar),
        double(.eventLeadMinutes, \.eventLeadMinutes, 1...60),
        bool(.activityDuringEvents, \.activityDuringEvents),
        bool(.timeToLeave, \.timeToLeave),
        choice(.transportType, \.transportType),
        double(.leaveBufferMinutes, \.leaveBufferMinutes, 0...60),
        choice(.calendarApp, \.calendarApp),
        strings(.excludedCalendarIDs, \.excludedCalendarIDs),
        bool(.enableWeather, \.enableWeather),
        choice(.temperatureUnit, \.temperatureUnit),
        string(.weatherCity, \.weatherCity),

        bool(.enableLockScreen, \.enableLockScreen),
        bool(.lockScreenWidgets, \.lockScreenWidgets),
        bool(.lockWidgetNowPlaying, \.lockWidgetNowPlaying),
        bool(.lockWidgetBattery, \.lockWidgetBattery),
        bool(.lockWidgetDevices, \.lockWidgetDevices),
        bool(.lockWidgetCalendar, \.lockWidgetCalendar),
        bool(.lockWidgetWeather, \.lockWidgetWeather),
        bool(.lockWidgetFocus, \.lockWidgetFocus),
        bool(.keepAwake, \.keepAwake),

        bool(.soundsEnabled, \.soundsEnabled),
        bool(.lockSounds, \.lockSounds),
        bool(.lowBatterySound, \.lowBatterySound),
        bool(.deviceLowBatterySound, \.deviceLowBatterySound),
        bool(.sleepFocusSound, \.sleepFocusSound),
        bool(.eventSound, \.eventSound),
        bool(.timeToLeaveSound, \.timeToLeaveSound),
        bool(.hourlyChime, \.hourlyChime),

        bool(.hasCompletedOnboarding, \.hasCompletedOnboarding),
    ]
}
