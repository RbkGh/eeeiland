import Foundation

/// Pure state machine deciding what the notch shows. All timing goes through `Scheduler`.
/// Presentation is recomputed from state after every input or timer; every timer captures
/// the generation of its slot and does nothing if the slot has since been superseded.
///
/// Priority: notification > quick peek > live activity > idle. Several live activities can be
/// active; `.locked` always wins, then `idleActivity` picks between the others. A swipe up on a
/// collapsed live activity dismisses it until it is deactivated and activated again.
@MainActor
public final class NotchEngine {
    private struct Slot<Value> {
        var value: Value?
        var generation = 0
        var timer: Cancellable?
    }

    private let scheduler: Scheduler
    public var hoverDelay: TimeInterval
    /// Hover (after `hoverDelay`) expands; when false only taps and swipes do.
    public var expandOnHover = true
    /// Idle content (nothing live) expands to the home view.
    public var expandIdle = false { didSet { refresh() } }
    public var idleActivity: IdleActivity = .mostRecent { didSet { refresh() } }
    public var swipeToDismiss = true
    public var swipeToSkip = true
    /// While false, idle content is never shown expanded and hover does nothing (e.g. hidden in fullscreen).
    public var isSuspended = false { didSet { if isSuspended { wantsExpanded = false }; refresh() } }

    public private(set) var presentation = NotchPresentation(content: .idle, isExpanded: false)
    public var onChange: ((NotchPresentation) -> Void)?
    private var observers: [(id: Int, handler: (NotchPresentation) -> Void)] = []
    private var nextObserverID = 0
    public var onAction: ((EngineAction) -> Void)?
    private var actionObservers: [(EngineAction) -> Void] = []

    private var notification = Slot<NotificationKind>()
    private var peek = Slot<QuickPeek>()
    private var hoverExpand = Slot<Void>()
    private var hoverCollapse = Slot<Void>()
    private var wantsExpanded = false
    private var expandedChoice: ExpandedActivity?
    /// Active activities with the order in which they were activated.
    private var active: [LiveActivity: Int] = [:]
    private var activationCounter = 0
    private var dismissed: Set<LiveActivity> = []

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

    /// Additional action listeners (haptics, sounds), called after `onAction`.
    public func addActionObserver(_ handler: @escaping (EngineAction) -> Void) {
        actionObservers.append(handler)
    }

    // MARK: State inputs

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

    /// Ends the current notification early (e.g. the HUD was dismissed).
    public func dismissNotification() {
        notification.timer?.cancel()
        notification.generation += 1
        notification.value = nil
        notification.timer = nil
        refresh()
    }

    /// M1 shorthand: `.playing` activates media, `.none` deactivates it.
    public func setLiveActivity(_ activity: LiveActivity) {
        setActivity(.playing, active: activity == .playing)
    }

    public func setActivity(_ activity: LiveActivity, active isActive: Bool) {
        guard activity != .none else { return }
        if isActive {
            guard active[activity] == nil else { return }
            activationCounter += 1
            active[activity] = activationCounter
        } else {
            guard active.removeValue(forKey: activity) != nil else { return }
            dismissed.remove(activity)
            // The expanded view of an activity that ended closes with it.
            if presentation.isExpanded, presentation.content == .live(activity) || expandedChoice == Self.expanded(for: activity) {
                wantsExpanded = false
                expandedChoice = nil
            }
        }
        refresh()
    }

    public func isActive(_ activity: LiveActivity) -> Bool { active[activity] != nil }

    /// Clears every dismissal (e.g. from a menu item).
    public func restoreDismissed() {
        dismissed.removeAll()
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
            guard expandOnHover else { return }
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

    public func tap() {
        if presentation.isExpanded { return }
        requestExpansion()
    }

    public func swipe(_ direction: SwipeDirection) {
        switch direction {
        case .down:
            if presentation.isExpanded { cycleExpanded() } else { requestExpansion() }
        case .up:
            if presentation.isExpanded {
                collapse()
            } else if swipeToDismiss, case .live(let activity) = presentation.content, activity != .locked {
                dismissed.insert(activity)
                refresh()
                emit(.dismissed)
            }
        case .left:
            if swipeToSkip { emit(.skipNext) }
        case .right:
            if swipeToSkip { emit(.skipPrevious) }
        }
    }

    public func collapse() {
        let was = presentation.isExpanded
        wantsExpanded = false
        expandedChoice = nil
        refresh()
        if was && !presentation.isExpanded { emit(.collapsed) }
    }

    /// Opens a specific expanded view (e.g. from a deep link or a button in the home view).
    public func expand(to activity: ExpandedActivity) {
        guard !isSuspended, available.contains(activity) else { return }
        wantsExpanded = true
        expandedChoice = activity
        let was = presentation.isExpanded
        refresh()
        if !was && presentation.isExpanded { emit(.expanded) }
    }

    /// Expanded views that make sense right now, in cycling order.
    public var available: [ExpandedActivity] {
        var list: [ExpandedActivity] = []
        if active[.playing] != nil || peek.value == .playing { list.append(.nowPlaying) }
        if active[.calendar] != nil || peek.value == .calendar { list.append(.calendar) }
        if expandIdle { list.append(.home) }
        return list
    }

    private func cycleExpanded() {
        let options = available
        guard options.count > 1 else { return }
        let current = options.firstIndex(of: presentation.expanded) ?? -1
        expandedChoice = options[(current + 1) % options.count]
        refresh()
    }

    /// Expansion is only requested when the underlying content (not a notification on top of it) can expand.
    private func requestExpansion() {
        guard !isSuspended else { return }
        let base = baseContent()
        guard isExpandable(base) else { return }
        let was = presentation.isExpanded
        wantsExpanded = true
        expandedChoice = nil
        refresh()
        if !was && presentation.isExpanded { emit(.expanded) }
    }

    private func emit(_ action: EngineAction) {
        onAction?(action)
        for observer in actionObservers { observer(action) }
    }

    // MARK: Derivation

    private static func expanded(for activity: LiveActivity) -> ExpandedActivity? {
        switch activity {
        case .playing: .nowPlaying
        case .calendar: .calendar
        default: nil
        }
    }

    /// The live activity to show, ignoring dismissed ones.
    public var visibleActivity: LiveActivity {
        let candidates = active.filter { !dismissed.contains($0.key) }
        if candidates[.locked] != nil { return .locked }
        switch idleActivity {
        case .playing where candidates[.playing] != nil: return .playing
        case .calendar where candidates[.calendar] != nil: return .calendar
        default: break
        }
        return candidates.max(by: { $0.value < $1.value })?.key ?? .none
    }

    private func baseContent() -> NotchContent {
        if let p = peek.value, p != .none { return .quickPeek(p) }
        let live = visibleActivity
        return live == .none ? .idle : .live(live)
    }

    private func isExpandable(_ content: NotchContent) -> Bool {
        switch content {
        case .live(.playing), .live(.calendar), .quickPeek(.playing), .quickPeek(.calendar): true
        case .idle: expandIdle && !isSuspended
        default: false
        }
    }

    private func refresh() {
        let base = baseContent()
        let content: NotchContent = notification.value.map { .notification($0) } ?? base
        let expandable = isExpandable(base)
        // Non-expandable underlying content means the expansion request is stale.
        if !expandable { wantsExpanded = false; expandedChoice = nil }
        let isExpanded = wantsExpanded && expandable && notification.value == nil
        var expanded = expandedChoice ?? base.defaultExpanded
        if isExpanded, !available.contains(expanded) {
            expanded = available.first ?? base.defaultExpanded
        }
        let next = NotchPresentation(content: content, isExpanded: isExpanded, expanded: expanded)
        guard next != presentation else { return }
        presentation = next
        onChange?(next)
        for observer in observers { observer.handler(next) }
    }
}
