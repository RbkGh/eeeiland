import Foundation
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

    @ObservationIgnored private let engine: NotchEngine
    @ObservationIgnored private let tap: MediaKeyTapping
    @ObservationIgnored private let audio: AudioOutputControlling
    @ObservationIgnored private let brightness: BrightnessControlling
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private var retryTimer: Timer?
    @ObservationIgnored private let log = Logger(subsystem: "com.eeeiland.app", category: "HUDManager")

    init(engine: NotchEngine, tap: MediaKeyTapping, audio: AudioOutputControlling,
         brightness: BrightnessControlling, settings: SettingsStore) {
        self.engine = engine
        self.tap = tap
        self.audio = audio
        self.brightness = brightness
        self.settings = settings
    }

    func start() {
        tap.handler = { [weak self] event in
            guard let self else { return false }
            return MainActor.assumeIsolated { self.handle(event) }
        }
        if attemptStart() { return }
        retryTimer?.invalidate()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.attemptStart() { self.cancelRetry() }
            }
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
        engine.present(.volume(level: Double.random(in: 0...1), muted: false), duration: Durations.hud)
    }

    func showFakeBrightness() {
        engine.present(.brightness(level: Double.random(in: 0...1)), duration: Durations.hud)
    }

    private func attemptStart() -> Bool {
        let ok = tap.start()
        isTapInstalled = ok
        if ok { log.info("media key tap installed") }
        return ok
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
            guard event.isDown else { return true }
            let next = LevelStep.applyVolumeKey(event.key, level: current, muted: audio.isMuted ?? false,
                                                fine: event.isFine)
            audio.setVolume(next.level)
            audio.setMuted(next.muted)
            engine.present(.volume(level: next.level, muted: next.muted), duration: Durations.hud)
        case .brightnessUp, .brightnessDown:
            guard event.isDown else { return true }
            let level = LevelStep.stepped(brightness.brightness() ?? 0, up: event.key == .brightnessUp,
                                          fine: event.isFine)
            brightness.setBrightness(level)
            engine.present(.brightness(level: level), duration: Durations.hud)
        }
        return true
    }
}
