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
    private var monitor: BatteryMonitor
    private let log = Logger(subsystem: "com.eeeiland.app", category: "BatteryManager")

    init(engine: NotchEngine, power: PowerSourceMonitoring, settings: SettingsStore) {
        self.engine = engine
        self.power = power
        self.settings = settings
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
        guard let kind = monitor.update(state) else { return }
        present(kind)
    }

    private func handleLowPowerMode(_ enabled: Bool) {
        guard let kind = monitor.lowPowerModeChanged(enabled) else { return }
        present(kind)
    }

    private func present(_ kind: NotificationKind) {
        guard settings.settings.enableBattery else { return }
        engine.present(kind, duration: Durations.battery)
    }
}
