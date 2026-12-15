import AppKit
import EeeilandCore

/// Trackpad haptic tick on notch interactions (expand, collapse, dismiss, skip), debounced so a
/// burst of actions produces one tap.
@MainActor
final class Haptics {
    private let settings: SettingsStore
    private var lastPerformed: Date?
    private var isAttached = false
    private static let debounce: TimeInterval = 0.15

    init(settings: SettingsStore) { self.settings = settings }

    /// Subscribes to engine actions. Idempotent.
    func attach(to engine: NotchEngine) {
        guard !isAttached else { return }
        isAttached = true
        engine.addActionObserver { [weak self] action in
            switch action {
            case .expanded, .collapsed, .dismissed, .skipNext, .skipPrevious: self?.perform()
            }
        }
    }

    func perform() {
        guard settings.settings.hapticFeedback else { return }
        let now = Date()
        if let lastPerformed, now.timeIntervalSince(lastPerformed) < Self.debounce { return }
        lastPerformed = now
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}
