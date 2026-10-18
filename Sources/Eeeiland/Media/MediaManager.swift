import Foundation
import Observation
import os
import EeeilandCore
import EeeilandShared
import EeeilandSystem

/// Owns the now-playing source: the MediaRemote XPC helper, or AppleScript polling of Music/Spotify
/// when the helper stays silent or its connection is invalidated. All observable state, the presenter
/// and the engine are touched on the main actor only; AppleScript runs on one serial background queue.
@MainActor
@Observable
final class MediaManager: NSObject, NowPlayingClientProtocol {
    private(set) var track: Track?
    private(set) var isHelperConnected = false
    private(set) var isFallbackActive = false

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
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var isPollInFlight = false
    /// A debug track injected via `injectFake`; it survives nil updates until a real track arrives.
    @ObservationIgnored private var fake: Track?

    init(engine: NotchEngine, presenter: NowPlayingPresenter, appleScript: AppleScriptMediaProviding,
         settings: SettingsStore) {
        self.engine = engine
        self.presenter = presenter
        self.appleScript = appleScript
        self.settings = settings
        super.init()
    }

    // MARK: Lifecycle

    func start() {
        guard connection == nil, !isFallbackActive else { return }
        engine.onAction = { [weak self] action in
            guard let self, self.track != nil else { return }
            switch action {
            case .skipNext: self.send(.nextTrack)
            case .skipPrevious: self.send(.previousTrack)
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
        restartTimer?.cancel()
        restartTimer = nil
        stopPolling()
        if let connection {
            self.connection = nil
            (connection.remoteObjectProxy as? NowPlayingHelperProtocol)?.stop()
            connection.invalidate()
        }
        isHelperConnected = false
        isFallbackActive = false
        fake = nil
        track = nil
        presenter.update(nil)
    }

    // MARK: Commands

    func send(_ c: MediaCommand) {
        if fake != nil {
            applyToFake(c)
        } else if isHelperConnected, let helper {
            helper.send(command: c.rawValue)
        } else {
            let script = ConfinedScript(appleScript)
            appleScriptQueue.async { script.value.send(c) }
        }
    }

    func seek(to seconds: TimeInterval) {
        guard seconds.isFinite else { return }
        if var fake {
            fake.elapsed = max(0, min(seconds, fake.duration))
            fake.timestamp = Date()
            inject(fake)
        } else if isHelperConnected, let helper {
            helper.seek(to: seconds)
        } else {
            let script = ConfinedScript(appleScript)
            appleScriptQueue.async { script.value.seek(to: seconds) }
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
        backoff.reset()
        if !isHelperConnected {
            isHelperConnected = true
            if isFallbackActive {
                stopPolling()
                isFallbackActive = false
            }
            log.info("now playing source: MediaRemote helper connected (first push \(info == nil ? "nil" : "track", privacy: .public))")
        }
        apply(info.map(Self.track(from:)))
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
                self.switchToFallback(reason: "no helper info within \(Durations.helperFirstInfo) s")
            }
        }
        firstInfoTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Durations.helperFirstInfo, execute: item)
    }

    private func cancelFirstInfoTimer() {
        firstInfoTimer?.cancel()
        firstInfoTimer = nil
    }

    private func connectionInterrupted(_ interrupted: NSXPCConnection?) {
        guard let interrupted, interrupted === connection else { return }
        cancelFirstInfoTimer()
        isHelperConnected = false
        let delay = backoff.next()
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
        restartTimer?.cancel()
        restartTimer = nil
        switchToFallback(reason: "helper connection invalidated")
    }

    // MARK: AppleScript fallback

    private func switchToFallback(reason: String) {
        cancelFirstInfoTimer()
        isHelperConnected = false
        guard !isFallbackActive else { return }
        isFallbackActive = true
        log.info("now playing source: AppleScript fallback (\(reason, privacy: .public))")
        let timer = Timer(timeInterval: Durations.appleScriptPoll, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
        poll()
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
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
                    guard self.isFallbackActive else { return }
                    self.apply(polled)
                }
            }
        }
    }

    // MARK: State

    /// Entry point for every source update.
    private func apply(_ reported: Track?) {
        if fake != nil {
            guard reported != nil else { return }
            fake = nil
        }
        publish(reported)
    }

    private func inject(_ t: Track) {
        fake = t
        publish(t)
    }

    private func publish(_ t: Track?) {
        let visible = settings.settings.enableNowPlaying ? t : nil
        track = visible
        presenter.update(visible)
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
