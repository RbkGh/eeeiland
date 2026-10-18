import Foundation

@MainActor
public final class NowPlayingPresenter {
    private let engine: NotchEngine
    private let scheduler: Scheduler
    private let idleDuration: TimeInterval
    private let peekDuration: TimeInterval
    private var idleTimer: Cancellable?
    private var lastIdentity: String?

    public init(engine: NotchEngine, scheduler: Scheduler,
                idleDuration: TimeInterval = Durations.mediaIdle,
                peekDuration: TimeInterval = Durations.quickPeek) {
        self.engine = engine
        self.scheduler = scheduler
        self.idleDuration = idleDuration
        self.peekDuration = peekDuration
    }

    public func update(_ track: Track?) {
        guard let track else {
            cancelIdleTimer()
            engine.setLiveActivity(.none)
            return
        }
        if track.isPlaying {
            cancelIdleTimer()
            engine.setLiveActivity(.playing)
            if track.identity != lastIdentity {
                engine.quickPeek(.playing, duration: peekDuration)
            }
        } else {
            engine.setLiveActivity(.playing)
            if idleTimer == nil {
                idleTimer = scheduler.schedule(after: idleDuration) { [weak self] in
                    guard let self else { return }
                    self.idleTimer = nil
                    self.engine.setLiveActivity(.none)
                }
            }
        }
        lastIdentity = track.identity
    }

    private func cancelIdleTimer() {
        idleTimer?.cancel()
        idleTimer = nil
    }
}
