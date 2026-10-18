import Foundation

public struct Backoff {
    private var current: TimeInterval = 1
    public init() {}

    public mutating func next() -> TimeInterval {
        let value = current
        current = min(current * 2, 30)
        return value
    }

    public mutating func reset() { current = 1 }
}
