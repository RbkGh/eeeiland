import Foundation
import EeeilandCore
import os

public protocol FocusMonitoring: AnyObject {
    /// Each `eventMessage` of the `com.apple.donotdisturb` subsystem, delivered on the main queue.
    var onMessage: ((String) -> Void)? { get set }
    var isRunning: Bool { get }
    func start()
    func stop()
}

/// Streams the Focus daemon's unified log through `/usr/bin/log stream` in a child process. The public log
/// tool needs no entitlement or prompt; private values in messages are redacted but mode identifiers are
/// logged as public. The process is restarted with exponential backoff whenever it exits.
public final class FocusMonitor: FocusMonitoring {
    public var onMessage: ((String) -> Void)?
    public private(set) var isRunning = false

    private var process: Process?
    private var backoff = Backoff()
    private var restartWork: DispatchWorkItem?
    private var startedAt = Date()
    /// Bumped by every start/stop so callbacks of an old process are ignored.
    private var generation = 0
    private let log = Logger(subsystem: "com.eeeiland.app", category: "FocusMonitor")

    static let arguments = ["stream", "--style", "ndjson", "--level", "info",
                            "--predicate", #"subsystem == "com.apple.donotdisturb""#]

    public init() {}

    deinit { terminate() }

    /// Call on the main queue.
    public func start() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard !isRunning else { return }
        isRunning = true
        backoff.reset()
        launch()
    }

    public func stop() {
        dispatchPrecondition(condition: .onQueue(.main))
        isRunning = false
        terminate()
    }

    private func terminate() {
        generation += 1
        restartWork?.cancel()
        restartWork = nil
        if let process, process.isRunning { process.terminate() }
        (process?.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
        process = nil
    }

    private func launch() {
        generation += 1
        let gen = generation
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        p.arguments = Self.arguments
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice

        // FileHandle calls the readability handler serially on a background queue: lines are split and
        // decoded there, only the messages hop to main.
        var buffer = Data()
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { handle.readabilityHandler = nil; return }
            buffer.append(chunk)
            var messages: [String] = []
            while let nl = buffer.firstIndex(of: 0x0A) {
                let line = buffer[buffer.startIndex..<nl]
                buffer.removeSubrange(buffer.startIndex...nl)
                if let m = Self.eventMessage(fromLine: Data(line)) { messages.append(m) }
            }
            guard !messages.isEmpty else { return }
            DispatchQueue.main.async {
                guard let self, self.generation == gen else { return }
                for m in messages { self.onMessage?(m) }
            }
        }
        p.terminationHandler = { [weak self] proc in
            let status = proc.terminationStatus
            DispatchQueue.main.async {
                guard let self, self.generation == gen, self.isRunning else { return }
                self.log.error("log stream exited (status \(status)); restarting")
                self.scheduleRestart()
            }
        }
        do {
            try p.run()
            process = p
            startedAt = Date()
            log.info("log stream started (pid \(p.processIdentifier))")
        } catch {
            log.error("log stream failed to launch: \(error.localizedDescription, privacy: .public)")
            scheduleRestart()
        }
    }

    private func scheduleRestart() {
        // A process that ran for a while before dying is a fresh failure, not a crash loop.
        if Date().timeIntervalSince(startedAt) > 60 { backoff.reset() }
        let delay = backoff.next()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isRunning else { return }
            self.launch()
        }
        restartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// The `eventMessage` of one ndjson line, or nil for headers and malformed lines.
    static func eventMessage(fromLine line: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { return nil }
        return obj["eventMessage"] as? String
    }
}

/// Initial Focus state from `~/Library/DoNotDisturb/DB`. The directory is TCC-protected: without Full Disk
/// Access every read fails and `read()` returns nil.
public enum FocusDatabase {
    public struct Snapshot: Equatable {
        public var active: FocusMode?
        public var infos: [String: FocusModeInfo]
    }

    public static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/DoNotDisturb/DB")
    }

    public static func read() -> Snapshot? {
        guard let assertions = try? Data(contentsOf: directory.appendingPathComponent("Assertions.json"))
        else { return nil }
        let configurations = try? Data(contentsOf: directory.appendingPathComponent("ModeConfigurations.json"))
        let infos = configurations.map(FocusDatabaseParser.modeInfos(from:)) ?? [:]
        let active = FocusDatabaseParser.activeIdentifier(from: assertions)
            .map { FocusLogParser.mode(identifier: $0, infos: infos) }
        return Snapshot(active: active, infos: infos)
    }
}
