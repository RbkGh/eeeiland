import Foundation
import EeeilandCore
import EeeilandSystem
import os

/// Feeds Bluetooth connect/disconnect events through `DevicePresenter`.
@MainActor
final class DeviceManager {
    private let engine: NotchEngine
    private let monitor: BluetoothMonitoring
    private let settings: SettingsStore
    private var presenter: DevicePresenter?
    private let log = Logger(subsystem: "com.eeeiland.app", category: "DeviceManager")

    init(engine: NotchEngine, monitor: BluetoothMonitoring, settings: SettingsStore) {
        self.engine = engine
        self.monitor = monitor
        self.settings = settings
    }

    func start() {
        guard presenter == nil else { return }
        let monitor = self.monitor
        let presenter = DevicePresenter(engine: engine, scheduler: MainQueueScheduler(),
                                        batteryReader: { monitor.battery(address: $0) })
        presenter.isEnabled = settings.settings.enableDeviceNotifications
        self.presenter = presenter
        // IOBluetooth may call back off the main queue; hop (never assume) before touching the presenter.
        // Async hopping also lets the seed below land before any connect callback is processed.
        monitor.onConnect = { [weak presenter] device in
            DispatchQueue.main.async { MainActor.assumeIsolated { presenter?.connected(device) } }
        }
        monitor.onDisconnect = { [weak presenter] device in
            DispatchQueue.main.async { MainActor.assumeIsolated { presenter?.disconnected(device) } }
        }
        let initial = monitor.start()
        presenter.seed(initial)
        log.info("monitor started; \(initial.count, privacy: .public) device(s) already connected")
    }

    func stop() {
        monitor.stop()
        monitor.onConnect = nil
        monitor.onDisconnect = nil
        presenter = nil
    }

    func settingsChanged() {
        presenter?.isEnabled = settings.settings.enableDeviceNotifications
    }

    func fakeConnect() {
        engine.present(.deviceConnected(Self.fakeDevice), duration: Durations.deviceConnected)
    }

    func fakeDisconnect() {
        engine.present(.deviceDisconnected(Self.fakeDevice), duration: Durations.deviceDisconnected)
    }

    private static let fakeDevice = BluetoothDevice(address: "fake", name: "AirPods Pro", kind: .airpodsPro,
                                                    battery: DeviceBattery(left: 80, right: 75))
}
