import Foundation
import ApplicationServices
import AppKit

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

    var urlString: String {
        switch self {
        case .accessibility: return "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        case .automation: return "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
        }
    }
}

public func openSystemSettings(_ pane: SystemSettingsPane) {
    guard let url = URL(string: pane.urlString) else { return }
    NSWorkspace.shared.open(url)
}
