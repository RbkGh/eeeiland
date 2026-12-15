import Foundation
import AppKit
import EeeilandCore
import os

public protocol AppleScriptMediaProviding: AnyObject {
    func poll() -> Track?
    func send(_ command: MediaCommand)
    func seek(to seconds: Double)
    /// Shuffle/repeat/like/link state of `bundleID`'s player (Music and Spotify only), nil when unavailable.
    func extras(bundleID: String) -> MediaExtras?
    func setShuffle(_ on: Bool, bundleID: String)
    func setRepeat(_ mode: RepeatMode, bundleID: String)
    func setLiked(_ liked: Bool, bundleID: String)
}

public extension AppleScriptMediaProviding {
    func extras(bundleID: String) -> MediaExtras? { nil }
    func setShuffle(_ on: Bool, bundleID: String) {}
    func setRepeat(_ mode: RepeatMode, bundleID: String) {}
    func setLiked(_ liked: Bool, bundleID: String) {}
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

    // MARK: Extras

    // `favorited` exists on macOS 14+; `loved` is the older term. A script that names an unknown term
    // does not compile, so each variant is a separate script.
    private static let musicExtrasFavorited = """
    tell application "Music"
      set s to shuffle enabled
      set r to song repeat as string
      set f to ""
      try
        set f to (favorited of current track) as string
      end try
      return (s as string) & "|||" & r & "|||" & f & "|||"
    end tell
    """
    private static let musicExtrasLoved = """
    tell application "Music"
      set s to shuffle enabled
      set r to song repeat as string
      set f to ""
      try
        set f to (loved of current track) as string
      end try
      return (s as string) & "|||" & r & "|||" & f & "|||"
    end tell
    """
    private static let spotifyExtras = """
    tell application "Spotify"
      set u to ""
      try
        set u to spotify url of current track
      end try
      return (shuffling as string) & "|||" & (repeating as string) & "|||" & "" & "|||" & u
    end tell
    """
    /// Which like term compiled for Music; nil until first tried.
    private var musicLikeTerm: String?

    public func extras(bundleID: String) -> MediaExtras? {
        guard let app = Self.apps.first(where: { $0.bundleID == bundleID }), isRunning(app) else { return nil }
        let output: String?
        if bundleID == MediaExtras.musicBundleID {
            if musicLikeTerm != "loved", let favorited = run(source: Self.musicExtrasFavorited) {
                musicLikeTerm = "favorited"
                output = favorited
            } else {
                output = run(source: Self.musicExtrasLoved)
                if output != nil { musicLikeTerm = "loved" }
            }
        } else {
            output = run(source: Self.spotifyExtras)
        }
        return output.flatMap { MediaExtras.parse($0, bundleID: bundleID) }
    }

    public func setShuffle(_ on: Bool, bundleID: String) {
        let property = bundleID == MediaExtras.spotifyBundleID ? "shuffling" : "shuffle enabled"
        execute("set \(property) to \(on)", bundleID: bundleID)
    }

    public func setRepeat(_ mode: RepeatMode, bundleID: String) {
        if bundleID == MediaExtras.spotifyBundleID {
            execute("set repeating to \(mode != .off)", bundleID: bundleID)
        } else {
            execute("set song repeat to \(mode.rawValue)", bundleID: bundleID)
        }
    }

    public func setLiked(_ liked: Bool, bundleID: String) {
        guard bundleID == MediaExtras.musicBundleID else { return }
        let term = musicLikeTerm ?? "favorited"
        execute("set \(term) of current track to \(liked)", bundleID: bundleID)
    }

    private func execute(_ statement: String, bundleID: String) {
        guard let app = Self.apps.first(where: { $0.bundleID == bundleID }), isRunning(app) else { return }
        _ = run(source: "tell application \"\(app.name)\" to \(statement)", cached: false)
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
