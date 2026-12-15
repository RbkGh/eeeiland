import AppKit
import EeeilandCore

/// Named feedback sounds. STUB: owned by the Focus/Lock/Sounds work item.
enum FeedbackSound: CaseIterable { case lock, unlock, lowBattery, lowPower, chime, event, directions, sleep, connect, volume }

@MainActor
final class SoundPlayer {
    private let settings: SettingsStore
    init(settings: SettingsStore) { self.settings = settings }
    func play(_ sound: FeedbackSound) {}
}
