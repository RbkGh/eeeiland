import Foundation
import AppKit
import EeeilandCore
import os

public protocol AppleScriptMediaProviding: AnyObject {
    func poll() -> Track?
    func send(_ command: MediaCommand)
    func seek(to seconds: Double)
}

/// Not thread-safe: use from a single serial queue (not main).
public final class AppleScriptMedia: AppleScriptMediaProviding {
    private struct App {
        let bundleID: String
        let name: String
        let pollSource: String
    }

    private static let apps: [App] = [
        App(bundleID: "com.apple.Music", name: "Music", pollSource: """
        tell application "Music"
          if player state is stopped then return "stopped"
          set t to current track
          return (player state as string) & "|||" & (name of t) & "|||" & (artist of t) & "|||" & (album of t) & "|||" & (duration of t) & "|||" & player position
        end tell
        """),
        App(bundleID: "com.spotify.client", name: "Spotify", pollSource: """
        tell application "Spotify"
          if player state is stopped then return "stopped"
          set t to current track
          return (player state as string) & "|||" & (name of t) & "|||" & (artist of t) & "|||" & (album of t) & "|||" & ((duration of t) / 1000) & "|||" & player position
        end tell
        """),
    ]

    private let log = Logger(subsystem: "com.eeeiland.app", category: "AppleScriptMedia")
    private var compiled: [String: NSAppleScript] = [:]
    private var target: App?

    public init() {}

    public func poll() -> Track? {
        var playing: (App, Track)?
        var paused: (App, Track)?
        for app in Self.apps where isRunning(app) {
            guard let output = run(source: app.pollSource),
                  let track = AppleScriptTrackParser.parse(output, bundleID: app.bundleID, now: Date()) else { continue }
            if track.isPlaying {
                playing = (app, track)
                break
            }
            if paused == nil { paused = (app, track) }
        }
        guard let (app, track) = playing ?? paused else { return nil }
        target = app
        return track
    }

    public func send(_ command: MediaCommand) {
        let verb: String
        switch command {
        case .togglePlayPause: verb = "playpause"
        case .play: verb = "play"
        case .pause: verb = "pause"
        case .nextTrack: verb = "next track"
        case .previousTrack: verb = "previous track"
        }
        execute(verb)
    }

    public func seek(to seconds: Double) {
        guard seconds.isFinite else {
            log.debug("seek rejected: non-finite value")
            return
        }
        let value = String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), max(0, seconds))
        execute("set player position to \(value)", cached: false)
    }

    private func execute(_ statement: String, cached: Bool = true) {
        guard let app = target.flatMap({ isRunning($0) ? $0 : nil }) ?? Self.apps.first(where: isRunning) else { return }
        _ = run(source: "tell application \"\(app.name)\" to \(statement)", cached: cached)
    }

    private func isRunning(_ app: App) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty
    }

    private func run(source: String, cached: Bool = true) -> String? {
        let script: NSAppleScript
        if cached, let existing = compiled[source] {
            script = existing
        } else {
            guard let new = NSAppleScript(source: source) else { return nil }
            var error: NSDictionary?
            guard new.compileAndReturnError(&error) else {
                log.debug("compile failed: \(String(describing: error), privacy: .public)")
                return nil
            }
            if cached { compiled[source] = new }
            script = new
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        if let error {
            log.debug("execute failed: \(String(describing: error), privacy: .public)")
            return nil
        }
        return result.stringValue
    }
}
