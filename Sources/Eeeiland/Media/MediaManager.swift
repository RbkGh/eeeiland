import AppKit
import Observation
import os
import EeeilandCore
import EeeilandShared
import EeeilandSystem

/// Owns the now-playing sources: the MediaRemote XPC helper and AppleScript polling of Music/Spotify.
/// Polling runs whenever the helper has no track to offer: it never pushed (first-info timeout or
/// invalidated connection) or its most recent push was nil. A non-nil helper push always wins.
/// All observable state, the presenter and the engine are touched on the main actor only;
/// AppleScript runs on one serial background queue.
@MainActor
@Observable
final class MediaManager: NSObject, NowPlayingClientProtocol {
    /// Where the published track came from; decides where commands go.
    private enum Source { case none, helper, fallback, fake }

    private(set) var track: Track?
    /// Has received a push on a live connection.
    private(set) var isHelperConnected = false
    /// AppleScript polling is running.
    private(set) var isFallbackActive = false
    /// Shuffle/repeat/like/link state of the source player; polled only while the expanded player shows.
    private(set) var extras: MediaExtras?
    /// When the share link was last copied (drives a brief checkmark).
    private(set) var linkCopiedAt: Date?
    /// Called on the main actor whenever the published `track` changes.
    @ObservationIgnored var onTrackChange: ((Track?) -> Void)?

    @ObservationIgnored private let engine: NotchEngine
    @ObservationIgnored private let presenter: NowPlayingPresenter
    @ObservationIgnored private let appleScript: AppleScriptMediaProviding
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let appleScriptQueue = DispatchQueue(label: "com.eeeiland.app.applescript", qos: .utility)
    @ObservationIgnored private let log = Logger(subsystem: "com.eeeiland.app", category: "MediaManager")

    @ObservationIgnored private var connection: NSXPCConnection?
    @ObservationIgnored private var backoff = Backoff()
    @ObservationIgnored private var firstInfoTimer: DispatchWorkItem?
    @ObservationIgnored private var restartTimer: DispatchWorkItem?
    /// Backoff policy: the restart delay is reset only after the connection has stayed up (no
    /// interruption) for `backoffResetInterval` since the first push after a restart. Resetting on
    /// every push would let a helper that crashes right after pushing restart every second.
    @ObservationIgnored private var backoffResetTimer: DispatchWorkItem?
    /// `backoff` has advanced since its last reset.
    @ObservationIgnored private var backoffAdvanced = false
    private static let backoffResetInterval: TimeInterval = 30
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var isPollInFlight = false
    /// The helper is considered unavailable (no push within the first-info window, or invalidated).
    @ObservationIgnored private var helperUnavailable = false
    /// The helper's most recent push was nil (or it has not pushed yet).
    @ObservationIgnored private var helperLastPushNil = true
    @ObservationIgnored private var source = Source.none
    /// A debug track injected via `injectFake`; it survives nil updates until a real track arrives.
    @ObservationIgnored private var fake: Track?
    @ObservationIgnored private var settingsObservation: SettingsObservation?
    @ObservationIgnored private var activationObserver: NSObjectProtocol?
    @ObservationIgnored private var frontmostBundleID: String?
    @ObservationIgnored private var extrasTimer: Timer?
    @ObservationIgnored private var isExtrasPollInFlight = false
    private static let extrasPollInterval: TimeInterval = 2

    init(engine: NotchEngine, presenter: NowPlayingPresenter, appleScript: AppleScriptMediaProviding,
         settings: SettingsStore) {
        self.engine = engine
        self.presenter = presenter
        self.appleScript = appleScript
        self.settings = settings
        super.init()
        applyPresenterSettings()
        settingsObservation = SettingsObservation(settings, {
            [$0.peekOnMediaChange, $0.hideWhileSourceActive, $0.showExtraControls] as [AnyHashable] + [$0.mediaIdleDuration]
        }) { [weak self] _ in
            self?.applyPresenterSettings()
            self?.updateExtrasPolling()
        }
        frontmostBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleID = app?.bundleIdentifier
            MainActor.assumeIsolated {
                self?.frontmostBundleID = bundleID
                self?.updateSuppression()
            }
        }
        engine.addObserver { [weak self] _ in self?.updateExtrasPolling() }
    }

    private func applyPresenterSettings() {
        let s = settings.settings
        presenter.peekOnChange = s.peekOnMediaChange
        presenter.idleDuration = s.mediaIdleDuration
        updateSuppression()
    }

    /// "Hide while the source app is frontmost".
    private func updateSuppression() {
        presenter.isSuppressed = settings.settings.hideWhileSourceActive
            && NowPlayingPresenter.isSourceFrontmost(trackBundleID: track?.bundleID, frontmostBundleID: frontmostBundleID)
    }

    // MARK: Lifecycle

    func start() {
        guard connection == nil, !helperUnavailable else { return }
        engine.onAction = { [weak self] action in
            guard let self, self.track != nil else { return }
            switch action {
            case .skipNext: self.send(.nextTrack)
            case .skipPrevious: self.send(.previousTrack)
            default: break
            }
        }

        let connection = NSXPCConnection(serviceName: nowPlayingServiceName)
        connection.remoteObjectInterface = NowPlayingXPC.helperInterface()
        connection.exportedInterface = NowPlayingXPC.clientInterface()
        connection.exportedObject = self
        connection.interruptionHandler = { [weak self, weak connection] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.connectionInterrupted(connection) }
            }
        }
        connection.invalidationHandler = { [weak self, weak connection] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.connectionInvalidated(connection) }
            }
        }
        self.connection = connection
        connection.resume()
        helper?.start()
        armFirstInfoTimer()
    }

    func stop() {
        engine.onAction = nil
        cancelFirstInfoTimer()
        cancelBackoffReset()
        restartTimer?.cancel()
        restartTimer = nil
        if let connection {
            self.connection = nil
            (connection.remoteObjectProxy as? NowPlayingHelperProtocol)?.stop()
            connection.invalidate()
        }
        isHelperConnected = false
        helperUnavailable = false
        helperLastPushNil = true
        updatePolling(reason: "stopped")
        fake = nil
        publish(nil, from: .none)
    }

    // MARK: Commands

    func send(_ c: MediaCommand) {
        switch route {
        case .fake: applyToFake(c)
        case .helper: helper?.send(command: c.rawValue)
        case .fallback, .none:
            let script = ConfinedScript(appleScript)
            appleScriptQueue.async { script.value.send(c) }
        }
    }

    func seek(to seconds: TimeInterval) {
        guard seconds.isFinite else { return }
        switch route {
        case .fake:
            guard var fake else { return }
            fake.elapsed = max(0, min(seconds, fake.duration))
            fake.timestamp = Date()
            inject(fake)
        case .helper: helper?.seek(to: seconds)
        case .fallback, .none:
            let script = ConfinedScript(appleScript)
            appleScriptQueue.async { script.value.seek(to: seconds) }
        }
    }

    /// Commands go to AppleScript only for a fallback track (or when there is no helper connection).
    private var route: Source {
        switch source {
        case .fake: return .fake
        case .fallback: return .fallback
        case .helper, .none: return connection != nil ? .helper : .fallback
        }
    }

    /// Debug: shows `t` as if a source reported it. Replaced by the next real (non-nil) track.
    func injectFake(_ t: Track) {
        inject(t)
    }

    // MARK: NowPlayingClientProtocol (arrives on an XPC queue)

    nonisolated func nowPlayingChanged(_ info: [String: Any]?) {
        let parsed = info.flatMap(NowPlayingInfo.init(dictionary:))
        DispatchQueue.main.async {
            MainActor.assumeIsolated { self.helperReported(parsed) }
        }
    }

    // MARK: Helper

    private var helper: NowPlayingHelperProtocol? {
        connection?.remoteObjectProxyWithErrorHandler { [log] error in
            log.error("helper call failed: \(error.localizedDescription, privacy: .public)")
        } as? NowPlayingHelperProtocol
    }

    private func helperReported(_ info: NowPlayingInfo?) {
        guard connection != nil else { return }
        cancelFirstInfoTimer()
        armBackoffReset()
        helperUnavailable = false
        if !isHelperConnected {
            isHelperConnected = true
            log.info("MediaRemote helper connected (first push \(info == nil ? "nil" : "track", privacy: .public))")
        }
        helperLastPushNil = info == nil
        if let info {
            updatePolling(reason: "helper pushed a track")
            apply(Self.track(from: info), from: .helper)
        } else {
            updatePolling(reason: "helper pushed nil")
            // Keep a track that polling already supplied; otherwise the helper's nil clears the notch.
            if source != .fallback { apply(nil, from: .none) }
        }
    }

    private static func track(from info: NowPlayingInfo) -> Track {
        Track(title: info.title, artist: info.artist, album: info.album, duration: info.duration,
              elapsed: info.elapsed, timestamp: info.timestamp, rate: info.rate, isPlaying: info.isPlaying,
              bundleID: info.bundleID, artwork: info.artwork)
    }

    private func armFirstInfoTimer() {
        cancelFirstInfoTimer()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.firstInfoTimer = nil
                self.helperUnavailable = true
                self.updatePolling(reason: "no helper info within \(Durations.helperFirstInfo) s")
            }
        }
        firstInfoTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Durations.helperFirstInfo, execute: item)
    }

    private func cancelFirstInfoTimer() {
        firstInfoTimer?.cancel()
        firstInfoTimer = nil
    }

    private func armBackoffReset() {
        guard backoffAdvanced, backoffResetTimer == nil else { return }
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.backoffResetTimer = nil
                self.backoff.reset()
                self.backoffAdvanced = false
            }
        }
        backoffResetTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.backoffResetInterval, execute: item)
    }

    private func cancelBackoffReset() {
        backoffResetTimer?.cancel()
        backoffResetTimer = nil
    }

    private func connectionInterrupted(_ interrupted: NSXPCConnection?) {
        guard let interrupted, interrupted === connection else { return }
        cancelFirstInfoTimer()
        cancelBackoffReset()
        isHelperConnected = false
        // Polling that was already running keeps running across the restart.
        helperUnavailable = isFallbackActive
        let delay = backoff.next()
        backoffAdvanced = true
        log.info("helper connection interrupted; restarting in \(delay, privacy: .public) s")
        restartTimer?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.connection === interrupted else { return }
                self.restartTimer = nil
                self.helper?.start()
                if !self.isFallbackActive { self.armFirstInfoTimer() }
            }
        }
        restartTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func connectionInvalidated(_ invalidated: NSXPCConnection?) {
        guard let invalidated, invalidated === connection else { return }
        connection = nil
        cancelFirstInfoTimer()
        cancelBackoffReset()
        restartTimer?.cancel()
        restartTimer = nil
        isHelperConnected = false
        helperUnavailable = true
        helperLastPushNil = true
        updatePolling(reason: "helper connection invalidated")
    }

    // MARK: AppleScript fallback

    /// Starts or stops polling to match the helper's state; logs each switch.
    private func updatePolling(reason: String) {
        let wanted = isHelperConnected ? helperLastPushNil : helperUnavailable
        guard wanted != isFallbackActive else { return }
        isFallbackActive = wanted
        if wanted {
            log.info("AppleScript fallback polling started (\(reason, privacy: .public))")
            let timer = Timer(timeInterval: Durations.appleScriptPoll, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.poll() }
            }
            RunLoop.main.add(timer, forMode: .common)
            pollTimer = timer
            poll()
        } else {
            log.info("AppleScript fallback polling stopped (\(reason, privacy: .public))")
            pollTimer?.invalidate()
            pollTimer = nil
        }
    }

    private func poll() {
        guard isFallbackActive, !isPollInFlight else { return }
        isPollInFlight = true
        let script = ConfinedScript(appleScript)
        appleScriptQueue.async { [weak self] in
            let polled = script.value.poll()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isPollInFlight = false
                    // A helper track that arrived meanwhile stopped polling and wins.
                    guard self.isFallbackActive else { return }
                    self.apply(polled, from: polled == nil ? .none : .fallback)
                }
            }
        }
    }

    // MARK: State

    /// Entry point for every source update. A fake track ignores nil updates.
    private func apply(_ reported: Track?, from origin: Source) {
        if fake != nil {
            guard reported != nil else { return }
            fake = nil
        }
        publish(reported, from: origin)
    }

    private func inject(_ t: Track) {
        fake = t
        publish(t, from: .fake)
    }

    private func publish(_ t: Track?, from origin: Source) {
        source = t == nil ? .none : origin
        let visible = settings.settings.enableNowPlaying ? t : nil
        let changed = visible != track
        track = visible
        updateSuppression()
        presenter.update(visible)
        if changed {
            onTrackChange?(visible)
            updateExtrasPolling()
            refreshExtras()
        }
    }

    // MARK: Extras (Music / Spotify via AppleScript)

    private var extrasBundleID: String? {
        guard let id = track?.bundleID, id == MediaExtras.musicBundleID || id == MediaExtras.spotifyBundleID else {
            return nil
        }
        return id
    }

    /// Polls extras every 2 s while the expanded player is on screen.
    private func updateExtrasPolling() {
        let p = engine.presentation
        let wanted = p.isExpanded && p.expanded == .nowPlaying && settings.settings.showExtraControls
            && extrasBundleID != nil
        if wanted, extrasTimer == nil {
            let timer = Timer(timeInterval: Self.extrasPollInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshExtras() }
            }
            RunLoop.main.add(timer, forMode: .common)
            extrasTimer = timer
            refreshExtras()
        } else if !wanted, let timer = extrasTimer {
            timer.invalidate()
            extrasTimer = nil
        }
    }

    private func refreshExtras() {
        guard let bundleID = extrasBundleID else {
            extras = nil
            return
        }
        guard extrasTimer != nil, !isExtrasPollInFlight else { return }
        isExtrasPollInFlight = true
        let script = ConfinedScript(appleScript)
        appleScriptQueue.async { [weak self] in
            let value = script.value.extras(bundleID: bundleID)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isExtrasPollInFlight = false
                    guard self.extrasBundleID == bundleID else { return }
                    if self.extras != value { self.extras = value }
                }
            }
        }
    }

    /// Runs `body` on the AppleScript queue, then re-reads the extras.
    private func extrasCommand(_ body: @escaping @Sendable (AppleScriptMediaProviding, String) -> Void) {
        guard let bundleID = extrasBundleID else { return }
        let script = ConfinedScript(appleScript)
        appleScriptQueue.async { [weak self] in
            body(script.value, bundleID)
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.refreshExtras() } }
        }
    }

    func toggleShuffle() {
        guard let on = extras?.shuffle else { return }
        extras?.shuffle = !on
        extrasCommand { $0.setShuffle(!on, bundleID: $1) }
    }

    func cycleRepeat() {
        guard let next = extras?.nextRepeat else { return }
        extras?.repeatMode = next
        extrasCommand { $0.setRepeat(next, bundleID: $1) }
    }

    func toggleLike() {
        guard let liked = extras?.liked else { return }
        extras?.liked = !liked
        extrasCommand { $0.setLiked(!liked, bundleID: $1) }
    }

    func copyLink() {
        guard let url = extras?.shareURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        linkCopiedAt = Date()
    }

    func copyTitle() {
        guard let track else { return }
        let text = [track.title, track.artist].filter { !$0.isEmpty }.joined(separator: " — ")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// Brings the player app to the front (launching it if needed).
    func openSourceApp() {
        guard let bundleID = track?.bundleID else { return }
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
            app.activate()
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    private func applyToFake(_ c: MediaCommand) {
        guard var fake else { return }
        let now = Date()
        let playing: Bool
        switch c {
        case .play: playing = true
        case .pause: playing = false
        case .togglePlayPause: playing = !fake.isPlaying
        case .nextTrack, .previousTrack: return
        }
        fake.elapsed = fake.elapsed(at: now)
        fake.timestamp = now
        fake.isPlaying = playing
        fake.rate = playing ? 1 : 0
        inject(fake)
    }
}

/// Carries the AppleScript provider onto `appleScriptQueue`. It is only ever used from that one serial
/// queue, which is the confinement `AppleScriptMedia` requires.
private struct ConfinedScript: @unchecked Sendable {
    let value: AppleScriptMediaProviding
    init(_ value: AppleScriptMediaProviding) { self.value = value }
}
