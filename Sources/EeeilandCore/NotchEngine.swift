import Foundation

/// Pure state machine deciding what the notch shows. All timing goes through `Scheduler`.
/// Presentation is recomputed from state after every input or timer; every timer captures
/// the generation of its slot and does nothing if the slot has since been superseded.
@MainActor
public final class NotchEngine {
    private struct Slot<Value> {
        var value: Value?
        var generation = 0
        var timer: Cancellable?
    }

    private let scheduler: Scheduler
    public var hoverDelay: TimeInterval
    public private(set) var presentation = NotchPresentation(content: .idle, isExpanded: false)
    public var onChange: ((NotchPresentation) -> Void)?
    public var onAction: ((EngineAction) -> Void)?

    private var notification = Slot<NotificationKind>()
    private var peek = Slot<QuickPeek>()
    private var liveActivity: LiveActivity = .none

    public init(scheduler: Scheduler, hoverDelay: TimeInterval = Durations.hoverDelay) {
        self.scheduler = scheduler
        self.hoverDelay = hoverDelay
    }

    public func present(_ kind: NotificationKind, duration: TimeInterval) {
        // Same-family HUDs and any other kind both replace the value, bump the generation
        // and reschedule; coalescing is therefore a timer extension.
        notification.timer?.cancel()
        notification.generation += 1
        notification.value = kind
        let generation = notification.generation
        notification.timer = scheduler.schedule(after: duration) { [weak self] in
            guard let self, self.notification.generation == generation else { return }
            self.notification.value = nil
            self.notification.timer = nil
            self.refresh()
        }
        refresh()
    }

    public func setLiveActivity(_ activity: LiveActivity) {
        liveActivity = activity
        refresh()
    }

    public func quickPeek(_ newPeek: QuickPeek, duration: TimeInterval) {
        peek.timer?.cancel()
        peek.generation += 1
        peek.value = newPeek
        let generation = peek.generation
        peek.timer = scheduler.schedule(after: duration) { [weak self] in
            guard let self, self.peek.generation == generation else { return }
            self.peek.value = nil
            self.peek.timer = nil
            self.refresh()
        }
        refresh()
    }

    // MARK: Task 3 (stubs)

    public func hoverChanged(_ inside: Bool) {}
    public func tap() {}
    public func swipe(_ direction: SwipeDirection) {}
    public func collapse() {}

    // MARK: Derivation

    private func refresh() {
        let content: NotchContent
        if let kind = notification.value {
            content = .notification(kind)
        } else if let p = peek.value, p != .none {
            content = .quickPeek(p)
        } else if liveActivity != .none {
            content = .live(liveActivity)
        } else {
            content = .idle
        }
        let next = NotchPresentation(content: content, isExpanded: presentation.isExpanded)
        guard next != presentation else { return }
        presentation = next
        onChange?(next)
    }
}
