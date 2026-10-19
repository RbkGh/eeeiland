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

    var urlString: String {
        switch self {
        case .accessibility: return "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        case .automation: return "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
        case .audioCapture: return "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        case .bluetooth: return "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth"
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
}
