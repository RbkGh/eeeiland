import Foundation

/// Reports whether input has been continuously silent for at least `threshold` seconds.
/// Any non-silent update restarts the count.
public struct SilenceDetector: Sendable {
    public let threshold: TimeInterval
    private var silentSince: TimeInterval?

    public init(threshold: TimeInterval) {
        self.threshold = threshold
    }

    /// Feeds one observation taken at `now`; returns true once silence has lasted `threshold`.
    public mutating func update(isSilent: Bool, now: TimeInterval) -> Bool {
        guard isSilent else {
            silentSince = nil
            return false
        }
        let since = silentSince ?? now
        silentSince = since
        return now - since >= threshold
    }

    public mutating func reset() { silentSince = nil }
}
