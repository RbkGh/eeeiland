import Foundation
import ApplicationServices
import AppKit
import EeeilandCore

public struct Capabilities: Equatable {
    public var displayServices: Bool
    public var mediaRemote: Bool
    public var accessibility: Bool

    public init(displayServices: Bool, mediaRemote: Bool, accessibility: Bool) {
        self.displayServices = displayServices
        self.mediaRemote = mediaRemote
        self.accessibility = accessibility
    }

    public static func probe() -> Capabilities {
        let ds = PrivateSymbols(path: "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices")
        let mr = PrivateSymbols(path: "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote")
        return Capabilities(displayServices: ds != nil, mediaRemote: mr != nil,
                            accessibility: AXIsProcessTrusted())
    }
}

public enum SystemSettingsPane {
    case accessibility
    case automation
    case audioCapture
    case bluetooth
    case calendars
    case location
    case fullDiskAccess

    var urlString: String {
        switch self {
        case .accessibility: return "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        case .automation: return "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
        case .audioCapture: return "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        case .bluetooth: return "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth"
        case .calendars: return "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
        case .location: return "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices"
        case .fullDiskAccess: return "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        }
    }
}

public func openSystemSettings(_ pane: SystemSettingsPane) {
    guard let url = URL(string: pane.urlString) else { return }
    NSWorkspace.shared.open(url)
}

public enum AutomationProbe {
    /// The apps the AppleScript fallback automates, with display names.
    public static let targets: [(name: String, bundleID: String)] = [
        ("Music", "com.apple.Music"),
        ("Spotify", "com.spotify.client"),
    ]

    /// Never prompts. Can block on Apple Events: call off the main thread.
    public static func permission(bundleID: String) -> AutomationPermission {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        // aeDesc points into storage owned by `target`; keep it alive across the call.
        return withExtendedLifetime(target) {
            guard let desc = target.aeDesc else { return .unknown(-1) }
            let status = AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, false)
            return AutomationPermission(status: status)
        }
    }

    /// Asks macOS for permission, showing the consent prompt when it was never answered. The target must be
    /// running (otherwise `.appNotRunning`). Blocks until the user answers: call off the main thread.
    public static func request(bundleID: String) -> AutomationPermission {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        return withExtendedLifetime(target) {
            guard let desc = target.aeDesc else { return .unknown(-1) }
            let status = AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, true)
            return AutomationPermission(status: status)
        }
    }

    public static func isRunning(bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }
}
