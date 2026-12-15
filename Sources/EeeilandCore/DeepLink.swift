import Foundation

/// The settings window's sidebar tabs. Raw values are the canonical deep-link path components.
public enum SettingsTab: String, CaseIterable, Hashable, Sendable {
    case general, display, gestures, hud, battery, connectivity, focus, nowPlaying, calendar, lockScreen,
         sounds, about

    /// Accepts the raw value plus kebab/snake/lowercase spellings and a few aliases
    /// ("now-playing", "nowplaying", "weather", "lock-screen", "sound").
    public init?(path: String) {
        let key = path.lowercased().filter { $0 != "-" && $0 != "_" }
        switch key {
        case "general": self = .general
        case "display": self = .display
        case "gestures", "gesture": self = .gestures
        case "hud", "huds": self = .hud
        case "battery": self = .battery
        case "connectivity", "devices", "bluetooth": self = .connectivity
        case "focus": self = .focus
        case "nowplaying", "media": self = .nowPlaying
        case "calendar", "weather", "calendarweather", "calendarandweather": self = .calendar
        case "lockscreen", "lock": self = .lockScreen
        case "sounds", "sound": self = .sounds
        case "about": self = .about
        default: return nil
        }
    }
}

/// A requested on/off change; `toggle` flips the current state.
public enum SwitchAction: Equatable, Sendable {
    case on, off, toggle

    /// "1/0", "true/false", "yes/no", "on/off", "toggle" (case-insensitive); nil for anything else.
    public init?(query value: String) {
        switch value.lowercased() {
        case "1", "true", "yes", "on": self = .on
        case "0", "false", "no", "off": self = .off
        case "toggle": self = .toggle
        default: return nil
        }
    }
}

/// `eeeiland://` URLs, e.g. for Shortcuts automations.
///
/// - `eeeiland://settings[/<tab>]`
/// - `eeeiland://diagnostics`
/// - `eeeiland://keep-awake?on=0|1|toggle` (no `on` = toggle)
/// - `eeeiland://focus?on=0|1&name=Work` (no `on` = on)
/// - `eeeiland://expand?view=home|nowPlaying|calendar` (no `view` = home)
/// - `eeeiland://onboarding`
public enum DeepLink: Equatable, Sendable {
    case settings(SettingsTab?)
    case diagnostics
    case keepAwake(SwitchAction)
    case focus(on: Bool, name: String?)
    case expand(ExpandedActivity)
    case onboarding

    public static let scheme = "eeeiland"

    /// Nil for another scheme, an unknown host, an unknown tab/view or an invalid `on` value.
    public static func parse(_ url: URL) -> DeepLink? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == scheme,
              let host = components.host?.lowercased(), !host.isEmpty
        else { return nil }

        var query: [String: String] = [:]
        for item in components.queryItems ?? [] where query[item.name.lowercased()] == nil {
            query[item.name.lowercased()] = item.value ?? ""
        }
        let path = components.path.split(separator: "/").map(String.init)

        switch host.filter({ $0 != "-" && $0 != "_" }) {
        case "settings", "preferences":
            guard let first = path.first else { return .settings(nil) }
            guard let tab = SettingsTab(path: first) else { return nil }
            return .settings(tab)
        case "diagnostics":
            return .diagnostics
        case "keepawake":
            guard let raw = query["on"] else { return .keepAwake(.toggle) }
            return SwitchAction(query: raw).map(DeepLink.keepAwake)
        case "focus":
            let name = query["name"].flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
            guard let raw = query["on"] else { return .focus(on: true, name: name) }
            switch SwitchAction(query: raw) {
            case .on: return .focus(on: true, name: name)
            case .off: return .focus(on: false, name: name)
            default: return nil
            }
        case "expand":
            guard let raw = query["view"] else { return .expand(.home) }
            switch raw.lowercased().filter({ $0 != "-" && $0 != "_" }) {
            case "home": return .expand(.home)
            case "nowplaying", "media": return .expand(.nowPlaying)
            case "calendar": return .expand(.calendar)
            default: return nil
            }
        case "onboarding", "welcome":
            return .onboarding
        default:
            return nil
        }
    }
}
