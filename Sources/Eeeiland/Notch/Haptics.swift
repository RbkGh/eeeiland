import AppKit
import EeeilandCore

/// STUB: owned by the Notch/Media/HUD work item.
@MainActor
final class Haptics {
    private let settings: SettingsStore
    init(settings: SettingsStore) { self.settings = settings }
    func perform() {}
}
