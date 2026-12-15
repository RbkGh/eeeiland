import AppKit

/// Name and icon of a player app by bundle identifier, cached.
@MainActor
enum SourceApp {
    private static var icons: [String: NSImage] = [:]
    private static var names: [String: String] = [:]
    private static var missing: Set<String> = []

    static func icon(_ bundleID: String?) -> NSImage? {
        guard let bundleID, !missing.contains(bundleID) else { return nil }
        if let icon = icons[bundleID] { return icon }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            missing.insert(bundleID)
            return nil
        }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icons[bundleID] = icon
        return icon
    }

    static func name(_ bundleID: String?) -> String? {
        guard let bundleID else { return nil }
        if let name = names[bundleID] { return name }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.localizedName
        let name = running ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            .map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") }
        if let name { names[bundleID] = name }
        return name
    }
}
