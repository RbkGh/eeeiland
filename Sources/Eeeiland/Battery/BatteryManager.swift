import Foundation
import EeeilandCore
import EeeilandSystem
import os

/// Feeds power readings through `BatteryMonitor` and presents the resulting notifications.
@MainActor
final class BatteryManager {
    private let engine: NotchEngine
    private let power: PowerSourceMonitoring
    private let settings: SettingsStore
    private let sounds: SoundPlayer?
    private var monitor: BatteryMonitor
    private let log = Logger(subsystem: "com.eeeiland.app", category: "BatteryManager")

    init(engine: NotchEngine, power: PowerSourceMonitoring, settings: SettingsStore, sounds: SoundPlayer? = nil) {
        self.engine = engine
        self.power = power
        self.settings = settings
        self.sounds = sounds
        self.monitor = BatteryMonitor(threshold: settings.settings.lowBatteryThreshold)
    }

    func start() {
        let initial = power.current()
        guard initial.hasBattery else {
            log.info("no battery; battery notifications disabled")
            return
        }
        // First update only records state; seeding LPM avoids notifying when launched in it.
        _ = monitor.update(initial)
        BatteryLevelCache.lastLevel = initial.level
        _ = monitor.lowPowerModeChanged(power.isLowPowerMode)
        power.onChange = { [weak self] state in
            MainActor.assumeIsolated { self?.handle(state) }
        }
        power.onLowPowerModeChange = { [weak self] enabled in
            MainActor.assumeIsolated { self?.handleLowPowerMode(enabled) }
        }
        power.start()
    }

    func stop() {
        power.stop()
        power.onChange = nil
        power.onLowPowerModeChange = nil
    }

    func fakeCharging() {
        engine.present(.charging(level: 0.55), duration: Durations.battery)
    }

    func fakeLowBattery() {
        engine.present(.lowBattery(level: 0.19), duration: Durations.battery)
    }

    private func handle(_ state: BatteryState) {
        monitor.threshold = settings.settings.lowBatteryThreshold
        BatteryLevelCache.lastLevel = state.level
        guard let kind = monitor.update(state) else { return }
        present(kind)
    }

    private func handleLowPowerMode(_ enabled: Bool) {
        guard let kind = monitor.lowPowerModeChanged(enabled) else { return }
        present(kind)
    }

    private func present(_ kind: NotificationKind) {
        let s = settings.settings
        guard s.enableBattery else { return }
        switch kind {
        case .lowPowerMode:
            guard s.notifyLowPowerMode else { return }
            if s.plays(s.lowBatterySound) { sounds?.play(.lowPower) }
        case .lowBattery:
            if s.plays(s.lowBatterySound) { sounds?.play(.lowBattery) }
        default:
            break
        }
        engine.present(kind, duration: Durations.battery)
    }
}
