import Foundation

/// Bluetooth device notification policy: seeding, battery wait for audio
/// devices, and flap suppression on disconnect. A device that disconnects
/// during its battery wait produces no notification at all.
@MainActor
public final class DevicePresenter {
    private let engine: NotchEngine
    private let scheduler: Scheduler
    private let batteryReader: (String) -> DeviceBattery?

    public var isEnabled = true

    private var seeded: Set<String> = []
    private var batteryTimers: [String: Cancellable] = [:]
    private var holdTimers: [String: Cancellable] = [:]

    public init(engine: NotchEngine, scheduler: Scheduler, batteryReader: @escaping (String) -> DeviceBattery?) {
        self.engine = engine
        self.scheduler = scheduler
        self.batteryReader = batteryReader
    }

    public func seed(_ alreadyConnected: [BluetoothDevice]) {
        seeded.formUnion(alreadyConnected.map(\.address))
    }

    public func connected(_ device: BluetoothDevice) {
        let address = device.address
        if seeded.contains(address) { return }

        if let hold = holdTimers.removeValue(forKey: address) {
            hold.cancel()          // reconnect inside the flap hold: silent
            return
        }
        cancelBatteryWait(address)

        guard device.kind.isAudio, device.battery?.isEmpty ?? true else {
            presentConnected(device)
            return
        }
        pollBattery(for: device, remaining: Self.maxPolls)
    }

    public func disconnected(_ device: BluetoothDevice) {
        let address = device.address
        seeded.remove(address)
        // Gone before its connect notice was shown: show neither, and treat a reconnect as new.
        if let wait = batteryTimers.removeValue(forKey: address) {
            wait.cancel()
            return
        }
        holdTimers[address]?.cancel()
        holdTimers[address] = scheduler.schedule(after: Durations.deviceFlapHold) { [weak self] in
            guard let self else { return }
            self.holdTimers[address] = nil
            self.present(.deviceDisconnected(device), duration: Durations.deviceDisconnected)
        }
    }

    // MARK: - Private

    /// Number of polls that fit in the battery wait; counted, not accumulated,
    /// so the deadline is exact.
    private static let maxPolls = Int((Durations.deviceBatteryWait / Durations.deviceBatteryPoll).rounded())

    private func pollBattery(for device: BluetoothDevice, remaining: Int) {
        let address = device.address
        batteryTimers[address] = scheduler.schedule(after: Durations.deviceBatteryPoll) { [weak self] in
            guard let self else { return }
            self.batteryTimers[address] = nil
            let battery = self.batteryReader(address)
            let left = remaining - 1
            if let battery, !battery.isEmpty || left <= 0 {
                var d = device; d.battery = battery
                self.presentConnected(d)
            } else if left <= 0 {
                self.presentConnected(device)
            } else {
                self.pollBattery(for: device, remaining: left)
            }
        }
    }

    private func cancelBatteryWait(_ address: String) {
        batteryTimers.removeValue(forKey: address)?.cancel()
    }

    private func presentConnected(_ device: BluetoothDevice) {
        present(.deviceConnected(device), duration: Durations.deviceConnected)
    }

    private func present(_ kind: NotificationKind, duration: TimeInterval) {
        guard isEnabled else { return }
        engine.present(kind, duration: duration)
    }
}
