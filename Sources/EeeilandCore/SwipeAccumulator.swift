import Foundation

/// Accumulates trackpad scroll deltas and emits one swipe direction once the
/// dominant axis crosses `threshold`. Stays locked until `reset()`.
public struct SwipeAccumulator {
    private let threshold: Double
    private var sumX: Double = 0
    private var sumY: Double = 0
    private var locked = false

    public init(threshold: Double = 30) {
        self.threshold = threshold
    }

    public mutating func add(dx: Double, dy: Double, invertedFromDevice: Bool) -> SwipeDirection? {
        guard !locked else { return nil }
        // Normalise to physical finger movement: natural scrolling reports finger direction already.
        let sign: Double = invertedFromDevice ? 1 : -1
        sumX += sign * dx
        sumY += sign * dy
        guard max(abs(sumX), abs(sumY)) >= threshold else { return nil }
        locked = true
        if abs(sumX) >= abs(sumY) {
            return sumX > 0 ? .right : .left
        }
        return sumY > 0 ? .down : .up
    }

    public mutating func reset() {
        sumX = 0
        sumY = 0
        locked = false
    }
}
