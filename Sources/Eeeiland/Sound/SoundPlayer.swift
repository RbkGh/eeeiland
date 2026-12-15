import AppKit
import os
import EeeilandCore

/// Named feedback sounds.
enum FeedbackSound: CaseIterable { case lock, unlock, lowBattery, lowPower, chime, event, directions, sleep, connect, volume }

/// Plays feedback sounds from `/System/Library/Sounds` (never bundled assets). Respects the master
/// `soundsEnabled` switch; per-category toggles are checked by callers with `settings.plays(...)`.
@MainActor
final class SoundPlayer {
    private let settings: SettingsStore
    private var cache: [FeedbackSound: NSSound] = [:]
    private var missing: Set<FeedbackSound> = []
    private var lastPlayed: [FeedbackSound: Date] = [:]
    private let log = Logger(subsystem: "com.eeeiland.app", category: "SoundPlayer")

    /// The same sound is not restarted within this interval.
    static let minimumInterval: TimeInterval = 0.3

    init(settings: SettingsStore) { self.settings = settings }

    /// System sound names to try, in order. Names exist in `/System/Library/Sounds` on macOS 11–26; the
    /// fallbacks cover renames.
    static func candidates(for sound: FeedbackSound) -> [String] {
        switch sound {
        case .lock: ["Bottle", "Pop", "Tink"]
        case .unlock: ["Pop", "Tink"]
        case .lowBattery: ["Funk", "Basso", "Sosumi"]
        case .lowPower: ["Morse", "Tink"]
        case .chime: ["Glass", "Ping"]
        case .event: ["Hero", "Glass"]
        case .directions: ["Submarine", "Ping"]
        case .sleep: ["Purr", "Blow"]
        case .connect: ["Ping", "Pop"]
        case .volume: ["Tink", "Pop"]
        }
    }

    func play(_ sound: FeedbackSound) {
        guard settings.settings.soundsEnabled else { return }
        let now = Date()
        if let last = lastPlayed[sound], now.timeIntervalSince(last) < Self.minimumInterval { return }
        guard let player = resolve(sound) else { return }
        lastPlayed[sound] = now
        if player.isPlaying { player.stop() }
        player.play()
    }

    private func resolve(_ sound: FeedbackSound) -> NSSound? {
        if let s = cache[sound] { return s }
        if missing.contains(sound) { return nil }
        for name in Self.candidates(for: sound) {
            if let s = NSSound(named: NSSound.Name(name)) {
                cache[sound] = s
                return s
            }
        }
        missing.insert(sound)
        log.error("No system sound available for \(String(describing: sound), privacy: .public)")
        return nil
    }
}
