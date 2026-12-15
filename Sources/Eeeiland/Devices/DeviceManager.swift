import Foundation
import EeeilandCore
import EeeilandSystem
import os

/// Feeds Bluetooth connect/disconnect events through `DevicePresenter`, and polls connected audio
/// devices' batteries every 60 s for the low-battery warning.
@MainActor
final class DeviceManager {
    private let engine: NotchEngine
    private let monitor: BluetoothMonitoring
    private let settings: SettingsStore
    private let sounds: SoundPlayer?
    private var presenter: DevicePresenter?
    private var connectedAudio: [String: BluetoothDevice] = [:]
    private var warning = DeviceBatteryWarning()
    private var batteryTimer: Timer?
    private static let batteryPollInterval: TimeInterval = 60
    private let log = Logger(subsystem: "com.eeeiland.app", category: "DeviceManager")

    init(engine: NotchEngine, monitor: BluetoothMonitoring, settings: SettingsStore, sounds: SoundPlayer? = nil) {
        self.engine = engine
        self.monitor = monitor
        self.settings = settings
        self.sounds = sounds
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
        monitor.onConnect = { [weak self] device in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.deviceConnected(device) } }
        }
        monitor.onDisconnect = { [weak self] device in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.deviceDisconnected(device) } }
        }
        let initial = monitor.start()
        presenter.seed(initial)
        for device in initial where device.kind.isAudio { connectedAudio[device.address] = device }
        updateBatteryPolling()
        log.info("monitor started; \(initial.count, privacy: .public) device(s) already connected")
    }

    func stop() {
        monitor.stop()
        monitor.onConnect = nil
        monitor.onDisconnect = nil
        presenter = nil
        connectedAudio = [:]
        updateBatteryPolling()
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

    func fakeLowBattery() {
        var device = Self.fakeDevice
        device.battery = DeviceBattery(left: 12, right: 64)
        presentLowBattery(device)
    }

    private static let fakeDevice = BluetoothDevice(address: "fake", name: "AirPods Pro", kind: .airpodsPro,
                                                    battery: DeviceBattery(left: 80, right: 75))

    // MARK: Connection tracking

    private func deviceConnected(_ device: BluetoothDevice) {
        presenter?.connected(device)
        guard device.kind.isAudio else { return }
        connectedAudio[device.address] = device
        warning.reset(address: device.address)
        updateBatteryPolling()
    }

    private func deviceDisconnected(_ device: BluetoothDevice) {
        presenter?.disconnected(device)
        connectedAudio[device.address] = nil
        warning.reset(address: device.address)
        updateBatteryPolling()
    }

    // MARK: Low battery

    private func updateBatteryPolling() {
        let wanted = !connectedAudio.isEmpty
        if wanted, batteryTimer == nil {
            let timer = Timer(timeInterval: Self.batteryPollInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.pollBatteries() }
            }
            timer.tolerance = 5
            RunLoop.main.add(timer, forMode: .common)
            batteryTimer = timer
        } else if !wanted {
            batteryTimer?.invalidate()
            batteryTimer = nil
        }
    }

    private func pollBatteries() {
        for (address, device) in connectedAudio {
            guard let battery = monitor.battery(address: address) else { continue }
            var current = device
            current.battery = battery
            connectedAudio[address] = current
            guard let kind = warning.update(current), settings.settings.deviceLowBatteryWarning,
                  case .deviceLowBattery(let low) = kind else { continue }
            presentLowBattery(low)
        }
    }

    private func presentLowBattery(_ device: BluetoothDevice) {
        log.info("low battery on \(device.name, privacy: .private)")
        engine.present(.deviceLowBattery(device), duration: Durations.deviceLowBattery)
        if settings.settings.plays(settings.settings.deviceLowBatterySound) { sounds?.play(.lowBattery) }
    }
}
