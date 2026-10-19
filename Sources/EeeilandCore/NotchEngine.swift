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
    private var observers: [(id: Int, handler: (NotchPresentation) -> Void)] = []
    private var nextObserverID = 0
    public var onAction: ((EngineAction) -> Void)?

    private var notification = Slot<NotificationKind>()
    private var peek = Slot<QuickPeek>()
    private var hoverExpand = Slot<Void>()
    private var hoverCollapse = Slot<Void>()
    private var wantsExpanded = false
    private var liveActivity: LiveActivity = .none

    public init(scheduler: Scheduler, hoverDelay: TimeInterval = Durations.hoverDelay) {
        self.scheduler = scheduler
        self.hoverDelay = hoverDelay
    }

    /// Additional change listeners, called after `onChange` in registration order.
    @discardableResult
    public func addObserver(_ handler: @escaping (NotchPresentation) -> Void) -> Int {
        nextObserverID += 1
        observers.append((nextObserverID, handler))
        return nextObserverID
    }

    public func removeObserver(_ id: Int) {
        observers.removeAll { $0.id == id }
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
        if activity == .none { wantsExpanded = false }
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

    // MARK: Interaction

    public func hoverChanged(_ inside: Bool) {
        hoverCollapse.timer?.cancel()
        hoverCollapse.generation += 1
        hoverCollapse.timer = nil
        hoverExpand.timer?.cancel()
        hoverExpand.generation += 1
        hoverExpand.timer = nil
        if inside {
            let generation = hoverExpand.generation
            hoverExpand.timer = scheduler.schedule(after: hoverDelay) { [weak self] in
                guard let self, self.hoverExpand.generation == generation else { return }
                self.hoverExpand.timer = nil
                self.requestExpansion()
            }
        } else {
            let generation = hoverCollapse.generation
            hoverCollapse.timer = scheduler.schedule(after: Durations.hoverCollapse) { [weak self] in
                guard let self, self.hoverCollapse.generation == generation else { return }
                self.hoverCollapse.timer = nil
                self.collapse()
            }
        }
    }

    public func tap() { requestExpansion() }

    public func swipe(_ direction: SwipeDirection) {
        switch direction {
        case .down: requestExpansion()
        case .up: collapse()
        case .left: onAction?(.skipNext)
        case .right: onAction?(.skipPrevious)
        }
    }

    public func collapse() {
        wantsExpanded = false
        refresh()
    }

    /// Expansion is only requested when the underlying media content (not a notification
    /// on top of it) is expandable.
    private func requestExpansion() {
        guard peek.value == .playing || liveActivity == .playing else { return }
        wantsExpanded = true
        refresh()
    }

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
        let expandable: Bool
        switch content {
        case .live(.playing), .quickPeek(.playing): expandable = true
        default: expandable = false
        }
        // With no notification on top, non-expandable content means the expansion request is stale.
        if notification.value == nil && !expandable { wantsExpanded = false }
        let next = NotchPresentation(content: content, isExpanded: wantsExpanded && expandable)
        guard next != presentation else { return }
        presentation = next
        onChange?(next)
        for observer in observers { observer.handler(next) }
    }
}
