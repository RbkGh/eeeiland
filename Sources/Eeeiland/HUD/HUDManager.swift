import AppKit
import Observation
import EeeilandCore
import EeeilandSystem
import os

/// Replaces the system volume/brightness OSD: swallows the media keys it handles, applies the
/// step, and presents the level in the notch.
@MainActor
@Observable
final class HUDManager {
    private(set) var isTapInstalled = false
    /// Kind of the default output device, for the volume glyph.
    private(set) var outputKind: AudioOutputKind?

    @ObservationIgnored private let engine: NotchEngine
    @ObservationIgnored private let tap: MediaKeyTapping
    @ObservationIgnored private let audio: AudioOutputControlling
    @ObservationIgnored private let brightness: BrightnessControlling
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private var retryTimer: Timer?
    @ObservationIgnored private let log = Logger(subsystem: "com.eeeiland.app", category: "HUDManager")
    /// The volume changed during the current key press; the feedback sound plays on key up.
    @ObservationIgnored private var volumeChangedSinceKeyUp = false
    @ObservationIgnored private lazy var feedbackSound: NSSound? = {
        let path = "/System/Library/LoginPlugins/BezelServices.loginPlugin/Contents/Resources/volume.aiff"
        if FileManager.default.fileExists(atPath: path), let sound = NSSound(contentsOfFile: path, byReference: true) {
            return sound
        }
        return NSSound(named: "Pop")
    }()

    init(engine: NotchEngine, tap: MediaKeyTapping, audio: AudioOutputControlling,
         brightness: BrightnessControlling, settings: SettingsStore) {
        self.engine = engine
        self.tap = tap
        self.audio = audio
        self.brightness = brightness
        self.settings = settings
        refreshOutputDevice()
        // Fires on default-device changes as well as volume changes; the device query is cheap.
        let previous = audio.onChange
        audio.onChange = { [weak self] in
            previous?()
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.refreshOutputDevice() } }
        }
    }

    private func refreshOutputDevice() {
        let kind = audio.defaultDevice?.kind
        if kind != outputKind { outputKind = kind }
    }

    private var hudDuration: TimeInterval { settings.settings.hudDuration }

    func start() {
        tap.handler = { [weak self] event in
            guard let self else { return false }
            return MainActor.assumeIsolated { self.handle(event) }
        }
        attemptStart()
        // Health check every 2 s: retries until the tap can be created and recreates it if it is torn
        // down or stops working (e.g. Accessibility revoked and later re-granted while running).
        retryTimer?.invalidate()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkTap() }
        }
        RunLoop.main.add(timer, forMode: .common)
        retryTimer = timer
    }

    func stop() {
        cancelRetry()
        tap.stop()
        tap.handler = nil
        isTapInstalled = false
    }

    func showFakeVolume() {
        engine.present(.volume(level: Double.random(in: 0...1), muted: false), duration: hudDuration)
    }

    func showFakeBrightness() {
        engine.present(.brightness(level: Double.random(in: 0...1)), duration: hudDuration)
    }

    private func checkTap() {
        guard !tap.isRunning else { return }
        if isTapInstalled {
            log.notice("media key tap stopped working; recreating")
            tap.stop()
            isTapInstalled = false
        }
        attemptStart()
    }

    private func attemptStart() {
        let ok = tap.start() && tap.isRunning
        if !ok { tap.stop() }
        isTapInstalled = ok
        if ok { log.info("media key tap installed") }
    }

    /// Like macOS: one feedback blip on key up after a volume change, when both our setting and the
    /// system's "Play feedback when volume is changed" are on.
    private func playFeedbackIfNeeded() {
        defer { volumeChangedSinceKeyUp = false }
        guard volumeChangedSinceKeyUp, settings.settings.volumeFeedbackSound,
              AudioOutput.isSystemVolumeFeedbackEnabled, audio.isMuted != true, (audio.volume ?? 0) > 0,
              let sound = feedbackSound else { return }
        sound.stop()
        sound.play()
    }

    private func cancelRetry() {
        retryTimer?.invalidate()
        retryTimer = nil
    }

    /// Returns true to swallow the event; anything not handled falls through to the system OSD.
    private func handle(_ event: MediaKeyEvent) -> Bool {
        guard MediaKeyPolicy.shouldHandle(event.key, hudEnabled: settings.settings.enableHUD,
                                          brightnessAvailable: brightness.isAvailable) else { return false }
        switch event.key {
        case .soundUp, .soundDown, .mute:
            guard let current = audio.volume else { return false }
            guard event.isDown else {
                if event.key != .mute { playFeedbackIfNeeded() }
                return true
            }
            let next = LevelStep.applyVolumeKey(event.key, level: current, muted: audio.isMuted ?? false,
                                                fine: event.isFine)
            audio.setVolume(next.level)
            audio.setMuted(next.muted)
            if event.key != .mute { volumeChangedSinceKeyUp = true }
            refreshOutputDevice()
            engine.present(.volume(level: next.level, muted: next.muted), duration: hudDuration)
        case .brightnessUp, .brightnessDown:
            guard let current = brightness.brightness() else { return false }
            guard event.isDown else { return true }
            let level = LevelStep.stepped(current, up: event.key == .brightnessUp,
                                          fine: event.isFine)
            brightness.setBrightness(level)
            engine.present(.brightness(level: level), duration: hudDuration)
        }
        return true
    }
}
