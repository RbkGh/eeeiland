import Foundation

/// Automation (Apple Events) permission for one target app, as reported by
/// `AEDeterminePermissionToAutomateTarget` without prompting.
public enum AutomationPermission: Equatable, Sendable {
    case granted
    case denied
    case notDetermined
    /// The target is not running, so the permission cannot be determined (-600).
    case appNotRunning
    case unknown(Int32)

    public init(status: Int32) {
        switch status {
        case 0: self = .granted                 // noErr
        case -1743: self = .denied              // errAEEventNotPermitted
        case -1744: self = .notDetermined       // errAEEventWouldRequireUserConsent
        case -600: self = .appNotRunning        // procNotFound
        default: self = .unknown(status)
        }
    }

    public var label: String {
        switch self {
        case .granted: return "Granted"
        case .denied: return "Denied"
        case .notDetermined: return "Not yet asked"
        case .appNotRunning: return "Unknown (app not running)"
        case .unknown(let status): return "Unknown (\(status))"
        }
    }
}
