import Foundation

/// Values match MRMediaRemoteCommand.
public enum MediaCommand: Int, Sendable {
    case play = 0, pause = 1, togglePlayPause = 2, nextTrack = 4, previousTrack = 5
}

public struct Track: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    public var duration: TimeInterval
    public var elapsed: TimeInterval
    public var timestamp: Date
    public var rate: Double
    public var isPlaying: Bool
    public var bundleID: String?
    public var artwork: Data?

    public init(title: String, artist: String, album: String, duration: TimeInterval, elapsed: TimeInterval,
                timestamp: Date, rate: Double, isPlaying: Bool, bundleID: String? = nil, artwork: Data? = nil) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.elapsed = elapsed
        self.timestamp = timestamp
        self.rate = rate
        self.isPlaying = isPlaying
        self.bundleID = bundleID
        self.artwork = artwork
    }

    public var identity: String { [title, artist, album].joined(separator: "\u{1F}") }

    public func elapsed(at now: Date) -> TimeInterval {
        let value = max(0, elapsed + now.timeIntervalSince(timestamp) * rate)
        return duration > 0 ? min(value, duration) : value
    }

    public func progress(at now: Date) -> Double {
        duration <= 0 ? 0 : elapsed(at: now) / duration
    }
}
