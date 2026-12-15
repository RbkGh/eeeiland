import Foundation

/// Turns track updates into the `.playing` live activity and quick peeks.
/// A paused track stays live for `idleDuration`; a new track peeks when `peekOnChange`.
/// While `isSuppressed` (e.g. the source app is frontmost) the activity is kept off without
/// losing track state, and it comes back as soon as suppression ends.
@MainActor
public final class NowPlayingPresenter {
    private let engine: NotchEngine
    private let scheduler: Scheduler
    /// How long a paused track stays live. Applies to the next pause.
    public var idleDuration: TimeInterval
    public var peekDuration: TimeInterval
    /// Peek on track change.
    public var peekOnChange = true
    /// Hides the activity (no peeks either) without forgetting the track.
    public var isSuppressed = false {
        didSet { if isSuppressed != oldValue { apply() } }
    }

    private var idleTimer: Cancellable?
    private var lastIdentity: String?
    private var idleExpired = false
    /// The track wants the live activity (playing, or paused within the idle window).
    private var wantsLive = false

    public init(engine: NotchEngine, scheduler: Scheduler,
                idleDuration: TimeInterval = Durations.mediaIdle,
                peekDuration: TimeInterval = Durations.quickPeek) {
        self.engine = engine
        self.scheduler = scheduler
        self.idleDuration = idleDuration
        self.peekDuration = peekDuration
    }

    /// The source app is frontmost: same bundle identifier as the track's source.
    public nonisolated static func isSourceFrontmost(trackBundleID: String?, frontmostBundleID: String?) -> Bool {
        guard let trackBundleID, let frontmostBundleID, !trackBundleID.isEmpty else { return false }
        return trackBundleID == frontmostBundleID
    }

    public func update(_ track: Track?) {
        guard let track else {
            cancelIdleTimer()
            idleExpired = false
            lastIdentity = nil
            wantsLive = false
            apply()
            return
        }
        if track.isPlaying {
            cancelIdleTimer()
            idleExpired = false
            wantsLive = true
            apply()
            if track.identity != lastIdentity, peekOnChange, !isSuppressed {
                engine.quickPeek(.playing, duration: peekDuration)
            }
        } else {
            if track.identity != lastIdentity { idleExpired = false }
            if !idleExpired {
                wantsLive = true
                apply()
                if idleTimer == nil {
                    idleTimer = scheduler.schedule(after: idleDuration) { [weak self] in
                        guard let self else { return }
                        self.idleTimer = nil
                        self.idleExpired = true
                        self.wantsLive = false
                        self.apply()
                    }
                }
            }
        }
        lastIdentity = track.identity
    }

    private func apply() {
        engine.setActivity(.playing, active: wantsLive && !isSuppressed)
    }

    private func cancelIdleTimer() {
        idleTimer?.cancel()
        idleTimer = nil
    }
}
