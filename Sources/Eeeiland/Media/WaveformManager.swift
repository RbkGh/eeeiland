import Foundation
import Observation
import os
import EeeilandCore
import EeeilandSystem

/// Drives the live waveform: starts the system audio tap while `WaveformPolicy` wants capture,
/// analyzes the newest samples at `Durations.waveformFrame` on a utility queue and publishes the
/// smoothed band levels on the main actor. `levels` is nil whenever capture is not running, so the
/// bars fall back to their simulated animation.
@MainActor
@Observable
final class WaveformManager {
    /// Smoothed band levels in 0...1; nil while not capturing.
    private(set) var levels: [Double]?
    /// The tap is running and analysis is ticking.
    private(set) var isCapturing = false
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
    /// Published levels are quantized so silence (or a steady signal) stops invalidating the view.
    nonisolated private static let levelStep = 1.0 / 64
    /// Matches the bars' minimum height fraction; levels below it look identical.
    nonisolated private static let displayFloor = 0.15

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
        analysisQueue.async { analysis.reset(sampleRate: rate) }
        let timer = DispatchSource.makeTimerSource(queue: analysisQueue)
        timer.schedule(deadline: .now(), repeating: Durations.waveformFrame, leeway: .milliseconds(5))
        timer.setEventHandler { [weak self] in
            guard let raw = analysis.frame() else { return }
            let levels = raw.map(Self.quantized)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.session == current, self.isCapturing else { return }
                    if self.levels != levels { self.levels = levels }
                }
            }
        }
        frameTimer = timer
        isCapturing = true
        timer.resume()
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

    /// Applies the display floor, then rounds to `levelStep`.
    nonisolated private static func quantized(_ level: Double) -> Double {
        (max(level, displayFloor) / levelStep).rounded() * levelStep
    }

    /// `SpectrumAnalyzer` traps on a nonsensical rate.
    private static func sanitized(_ rate: Double) -> Double {
        rate.isFinite && rate > 0 ? rate : 48_000
    }
}

/// Analyzer, smoother and sample scratch. Confined to `WaveformManager.analysisQueue`.
private final class Analysis: @unchecked Sendable {
    private let buffer: SampleRingBuffer
    private let fftSize: Int
    private let bandCount: Int
    private var analyzer: SpectrumAnalyzer?
    private var sampleRate: Double = 0
    private var smoother: BandSmoother
    private var samples: [Float]

    init(buffer: SampleRingBuffer, fftSize: Int, bandCount: Int) {
        self.buffer = buffer
        self.fftSize = fftSize
        self.bandCount = bandCount
        smoother = BandSmoother(bandCount: bandCount)
        samples = [Float](repeating: 0, count: fftSize)
    }

    /// Rebuilds the analyzer when the rate changed and restarts smoothing from silence.
    func reset(sampleRate rate: Double) {
        if analyzer == nil || rate != sampleRate {
            analyzer = SpectrumAnalyzer(sampleRate: rate, bandCount: bandCount, fftSize: fftSize)
            sampleRate = rate
        }
        smoother = BandSmoother(bandCount: bandCount)
    }

    /// Smoothed levels of the newest `fftSize` samples; nil until enough samples were written.
    func frame() -> [Double]? {
        guard let analyzer, buffer.latest(fftSize, into: &samples) else { return nil }
        return smoother.update(analyzer.bands(samples))
    }
}
