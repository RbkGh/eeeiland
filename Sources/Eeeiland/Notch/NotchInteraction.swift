import AppKit
import EeeilandCore

/// Turns pointer and trackpad input over the notch shape into engine inputs: hover
/// transitions, taps and two-finger swipes. Never consumes events.
@MainActor
final class NotchInteraction: NSResponder {
    private let engine: NotchEngine
    private weak var view: NSView?
    private let interactiveRect: () -> CGRect
    private var trackingArea: NSTrackingArea?
    private var isInside = false
    private var swipe = SwipeAccumulator()
    /// Timestamp of the last phase-less (mouse wheel) scroll event.
    private var lastWheelEvent: TimeInterval?
    private var localScrollMonitor: Any?
    private var globalScrollMonitor: Any?

    init(view: NSView, engine: NotchEngine, interactiveRect: @escaping () -> CGRect) {
        self.engine = engine
        self.view = view
        self.interactiveRect = interactiveRect
        super.init()
        let area = NSTrackingArea(rect: .zero,
                                  options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        view.addTrackingArea(area)
        trackingArea = area
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func invalidate() {
        if let area = trackingArea { view?.removeTrackingArea(area) }
        trackingArea = nil
        setInside(false)
    }

    // MARK: Pointer

    override func mouseEntered(with event: NSEvent) { updateHover(event) }
    override func mouseMoved(with event: NSEvent) { updateHover(event) }
    override func mouseExited(with event: NSEvent) { setInside(false) }

    func mouseDown(at event: NSEvent) {
        guard let view, interactiveRect().contains(view.convert(event.locationInWindow, from: nil)) else { return }
        engine.tap()
    }

    /// Re-evaluates inside-ness without a mouse event, e.g. after the shape resized under a still pointer.
    func refreshHover() {
        guard let view, let window = view.window else { return }
        let point = view.convert(window.mouseLocationOutsideOfEventStream, from: nil)
        setInside(interactiveRect().contains(point))
    }

    private func updateHover(_ event: NSEvent) {
        guard let view else { return }
        setInside(interactiveRect().contains(view.convert(event.locationInWindow, from: nil)))
    }

    private func setInside(_ inside: Bool) {
        guard inside != isInside else { return }
        isInside = inside
        if inside {
            installScrollMonitors()
        } else {
            removeScrollMonitors()
            swipe.reset()
        }
        engine.hoverChanged(inside)
    }

    // MARK: Scroll / swipe

    private func installScrollMonitors() {
        guard localScrollMonitor == nil, globalScrollMonitor == nil else { return }
        localScrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated { self?.handleScroll(event) }
            return event
        }
        globalScrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated { self?.handleScroll(event) }
        }
    }

    private func removeScrollMonitors() {
        if let monitor = localScrollMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = globalScrollMonitor { NSEvent.removeMonitor(monitor) }
        localScrollMonitor = nil
        globalScrollMonitor = nil
    }

    private func handleScroll(_ event: NSEvent) {
        if event.phase.contains(.began) || event.phase.contains(.ended) || event.momentumPhase.contains(.ended) {
            swipe.reset()
        }
        // Mouse wheels send no phases: treat a gap of more than 0.3 s as the start of a new gesture.
        if event.phase.isEmpty && event.momentumPhase.isEmpty {
            if let last = lastWheelEvent, event.timestamp - last > 0.3 { swipe.reset() }
            lastWheelEvent = event.timestamp
        }
        // Momentum after the fingers lift would otherwise re-trigger the swipe that just fired.
        guard event.momentumPhase.isEmpty, !event.phase.contains(.ended) else { return }
        if let direction = swipe.add(dx: Double(event.scrollingDeltaX), dy: Double(event.scrollingDeltaY),
                                     invertedFromDevice: event.isDirectionInvertedFromDevice) {
            engine.swipe(direction)
        }
    }
}
