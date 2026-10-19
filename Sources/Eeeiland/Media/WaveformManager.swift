import Foundation
import Observation
import os
import EeeilandCore
import EeeilandSystem

/// Drives the live waveform: starts the system audio tap while `WaveformPolicy` wants capture,
/// analyzes the newest samples at `Durations.waveformFrame` on a utility queue and publishes the
/// smoothed band levels on the main actor. `levels` is nil whenever capture is not running, or the
/// tap has delivered only exact silence for `Durations.waveformSilence` (System Audio Recording not
/// granted yet), so the bars fall back to their simulated animation.
@MainActor
@Observable
final class WaveformManager {
    /// Smoothed band levels in 0...1; nil while not capturing or while no audio is received.
    private(set) var levels: [Double]?
    /// The tap is running and analysis is ticking.
    private(set) var isCapturing = false
    /// False once the running tap has delivered only exact zeros for `Durations.waveformSilence`
    /// (typically a denied or unanswered System Audio Recording permission); true again on real samples.
    private(set) var receivingAudio = true
    var lastError: OSStatus? { tap.lastError }

    @ObservationIgnored private let engine: NotchEngine
    @ObservationIgnored private let tap: AudioTapping
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let policy = WaveformPolicy(scheduler: MainQueueScheduler())
    @ObservationIgnored private let analysisQueue = DispatchQueue(label: "com.eeeiland.app.waveform", qos: .utility)
    @ObservationIgnored private let analysis: Analysis
    @ObservationIgnored private let log = Logger(subsystem: "com.eeeiland.app", category: "WaveformManager")

    @ObservationIgnored private var observerID: Int?
    @ObservationIgnored private var isPlaying = false
    @ObservationIgnored private var frameTimer: DispatchSourceTimer?
    /// Health check, every second while capture is wanted: retries a failed start (with backoff),
    /// notices a tap that stopped on its own and restarts analysis when the tap's sample rate changes.
    @ObservationIgnored private var healthCheck: Timer?
    /// Delay before each start retry: 1 s, 2 s, 4 s ... capped at 30 s; reset on success or when unwanted.
    @ObservationIgnored private var retryBackoff = Backoff()
    @ObservationIgnored private var nextRetry: Date?
    /// Bumped on every capture start/stop so frames queued by an earlier session are dropped.
    @ObservationIgnored private var session = 0
    @ObservationIgnored private var analyzedSampleRate: Double = 0
    @ObservationIgnored private var hasLoggedFailure = false

    private static let fftSize = 1024
    private static let bandCount = 4
    private static let healthCheckInterval: TimeInterval = 1

    init(engine: NotchEngine, tap: AudioTapping, settings: SettingsStore) {
        self.engine = engine
        self.tap = tap
        self.settings = settings
        analysis = Analysis(buffer: tap.buffer, fftSize: Self.fftSize, bandCount: Self.bandCount)
        policy.onWantedChange = { [weak self] wanted in self?.wantedChanged(wanted) }
        observerID = engine.addObserver { [weak self] _ in self?.updatePolicy() }
    }

    func trackChanged(_ track: Track?) {
        isPlaying = track?.isPlaying ?? false
        updatePolicy()
    }

    func settingsChanged() {
        updatePolicy()
    }

    private func updatePolicy() {
        policy.update(enabled: settings.settings.enableLiveWaveform, presentation: engine.presentation,
                      isPlaying: isPlaying)
    }

    // MARK: Capture

    private func wantedChanged(_ wanted: Bool) {
        if wanted {
            hasLoggedFailure = false
            retryBackoff.reset()
            nextRetry = nil
            startCapture()
            let timer = Timer(timeInterval: Self.healthCheckInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkHealth() }
            }
            RunLoop.main.add(timer, forMode: .common)
            healthCheck = timer
        } else {
            healthCheck?.invalidate()
            healthCheck = nil
            retryBackoff.reset()
            nextRetry = nil
            stopCapture()
            tap.stop()
        }
    }

    /// Starts the tap and the frame timer; on failure leaves levels nil and schedules the next retry.
    private func startCapture() {
        let status = tap.start()
        guard status == noErr, tap.isRunning else {
            if !hasLoggedFailure {
                hasLoggedFailure = true
                log.error("audio tap start failed: \(status); retrying with backoff")
            }
            nextRetry = Date().addingTimeInterval(retryBackoff.next())
            stopCapture()
            return
        }
        hasLoggedFailure = false
        retryBackoff.reset()
        nextRetry = nil
        log.info("audio tap started (\(self.tap.sampleRate, privacy: .public) Hz)")
        startFrames()
    }

    private func startFrames() {
        frameTimer?.cancel()
        session += 1
        let current = session
        let rate = Self.sanitized(tap.sampleRate)
        analyzedSampleRate = rate
        let analysis = self.analysis
        // Same serial queue as the timer handler, so the reset lands before the first frame.
        analysisQueue.async { analysis.reset(sampleRate: rate, session: current) }
        let timer = DispatchSource.makeTimerSource(queue: analysisQueue)
        timer.schedule(deadline: .now(), repeating: Durations.waveformFrame, leeway: .milliseconds(5))
        timer.setEventHandler { [weak self] in
            // Only changes hop to main; a steady state costs no main-queue work.
            guard let output = analysis.tick(session: current, now: ProcessInfo.processInfo.systemUptime)
            else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.session == current, self.isCapturing else { return }
                    self.apply(output)
                }
            }
        }
        frameTimer = timer
        isCapturing = true
        receivingAudio = true
        timer.resume()
    }

    private func apply(_ output: Analysis.Output) {
        if levels != output.levels { levels = output.levels }
        guard receivingAudio != output.receivingAudio else { return }
        receivingAudio = output.receivingAudio
        if output.receivingAudio {
            log.info("audio received again; showing live levels")
        } else {
            log.info("no audio received for \(Durations.waveformSilence, privacy: .public) s; showing simulated bars")
        }
    }

    /// Cancels the frame timer and clears the levels; the tap itself is left to the caller.
    private func stopCapture() {
        frameTimer?.cancel()
        frameTimer = nil
        session += 1
        isCapturing = false
        if levels != nil { levels = nil }
    }

    private func checkHealth() {
        guard policy.isCaptureWanted else { return }
        if !tap.isRunning {
            // A start that failed, or a default-output-device restart inside the tap that failed.
            if isCapturing { stopCapture() }
            if let nextRetry, Date() < nextRetry { return }
            startCapture()
        } else if !isCapturing {
            startFrames()
        } else if Self.sanitized(tap.sampleRate) != analyzedSampleRate {
            // The tap restarted itself on a device with a different rate.
            startFrames()
        }
    }

    /// `SpectrumAnalyzer` traps on a nonsensical rate.
    private static func sanitized(_ rate: Double) -> Double {
        rate.isFinite && rate > 0 ? rate : 48_000
    }
}

/// Analyzer, smoother, silence detection and sample scratch. Confined to `WaveformManager.analysisQueue`.
private final class Analysis: @unchecked Sendable {
    /// What the main actor shows: live levels while audio arrives, nil levels after sustained silence.
    struct Output: Equatable {
        var levels: [Double]?
        var receivingAudio: Bool
    }

    /// Published levels are quantized so silence (or a steady signal) stops invalidating the view.
    private static let levelStep = 1.0 / 64
    /// Matches the bars' minimum height fraction; levels below it look identical.
    private static let displayFloor = 0.15

    private let buffer: SampleRingBuffer
    private let fftSize: Int
    private let bandCount: Int
    private var analyzer: SpectrumAnalyzer?
    private var sampleRate: Double = 0
    private var smoother: BandSmoother
    private var samples: [Float]
    private var silence = SilenceDetector(threshold: Durations.waveformSilence)
    private var session = 0
    /// Last output handed to the main actor in this session.
    private var published: Output?

    init(buffer: SampleRingBuffer, fftSize: Int, bandCount: Int) {
        self.buffer = buffer
        self.fftSize = fftSize
        self.bandCount = bandCount
        smoother = BandSmoother(bandCount: bandCount)
        samples = [Float](repeating: 0, count: fftSize)
    }

    /// Starts `session`: rebuilds the analyzer when the rate changed, restarts smoothing and silence
    /// detection, and forgets what was published.
    func reset(sampleRate rate: Double, session: Int) {
        if analyzer == nil || rate != sampleRate {
            analyzer = SpectrumAnalyzer(sampleRate: rate, bandCount: bandCount, fftSize: fftSize)
            sampleRate = rate
        }
        smoother = BandSmoother(bandCount: bandCount)
        silence.reset()
        self.session = session
        published = nil
    }

    /// Analyzes the newest `fftSize` samples. Returns the output to publish, or nil when it equals the
    /// last one, too few samples were written, or the tick belongs to an earlier session.
    func tick(session: Int, now: TimeInterval) -> Output? {
        guard session == self.session, let analyzer, buffer.latest(fftSize, into: &samples) else { return nil }
        let isSilent = !samples.contains { $0 != 0 }
        let output: Output
        if silence.update(isSilent: isSilent, now: now) {
            // Live levels resume from rest when audio arrives again.
            if published?.receivingAudio != false { smoother = BandSmoother(bandCount: bandCount) }
            output = Output(levels: nil, receivingAudio: false)
        } else {
            let levels = smoother.update(analyzer.bands(samples)).map(Self.quantized)
            output = Output(levels: levels, receivingAudio: true)
        }
        guard output != published else { return nil }
        published = output
        return output
    }

    /// Applies the display floor, then rounds to `levelStep`.
    private static func quantized(_ level: Double) -> Double {
        (max(level, displayFloor) / levelStep).rounded() * levelStep
    }
}
