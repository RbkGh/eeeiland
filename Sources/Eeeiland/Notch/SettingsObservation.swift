import Foundation
import Observation
import EeeilandCore

/// Calls `onChange` on the main actor whenever the value `read` derives from the settings changes.
/// Lets managers react to their own settings without going through `AppDelegate.settingsChanged`.
/// Stops when the returned token is cancelled or released.
@MainActor
final class SettingsObservation {
    private let store: SettingsStore
    private let read: (EeeilandCore.Settings) -> AnyHashable
    private let onChange: () -> Void
    private var last: AnyHashable
    private var isActive = true

    init<T: Hashable>(_ store: SettingsStore, _ read: @escaping (EeeilandCore.Settings) -> T, onChange: @escaping (T) -> Void) {
        self.store = store
        self.read = { AnyHashable(read($0)) }
        self.onChange = { onChange(read(store.settings)) }
        self.last = AnyHashable(read(store.settings))
        track()
    }

    func cancel() { isActive = false }

    private func track() {
        guard isActive else { return }
        _ = withObservationTracking {
            store.settings
        } onChange: { [weak self] in
            // Fires before the new value is stored: read it on the next main-queue turn.
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.fire() } }
        }
    }

    private func fire() {
        guard isActive else { return }
        track()
        let value = read(store.settings)
        guard value != last else { return }
        last = value
        onChange()
    }
}
