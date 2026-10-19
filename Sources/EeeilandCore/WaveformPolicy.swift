import Foundation

/// Decides when audio capture for the live waveform should run. Starting is immediate;
/// stopping is delayed by `grace` so brief pauses and track changes do not churn the tap.
@MainActor
public final class WaveformPolicy {
    private let scheduler: Scheduler
    private let grace: TimeInterval
    private var stopTimer: Cancellable?
    private var generation = 0
    public private(set) var isCaptureWanted = false
    public var onWantedChange: ((Bool) -> Void)?

    public init(scheduler: Scheduler, grace: TimeInterval = Durations.waveformGrace) {
        self.scheduler = scheduler
        self.grace = grace
    }

    public func update(enabled: Bool, presentation: NotchPresentation, isPlaying: Bool) {
        let showsPlaying: Bool
        switch presentation.content {
        case .live(.playing), .quickPeek(.playing): showsPlaying = true
        default: showsPlaying = false
        }
        let wanted = enabled && isPlaying && showsPlaying
        if wanted {
            cancelStop()
            guard !isCaptureWanted else { return }
            isCaptureWanted = true
            onWantedChange?(true)
        } else if isCaptureWanted, stopTimer == nil {
            generation += 1
            let expected = generation
            stopTimer = scheduler.schedule(after: grace) { [weak self] in
                guard let self, self.generation == expected else { return }
                self.stopTimer = nil
                self.isCaptureWanted = false
                self.onWantedChange?(false)
            }
        }
    }

    private func cancelStop() {
        stopTimer?.cancel()
        stopTimer = nil
        generation += 1
    }
}
