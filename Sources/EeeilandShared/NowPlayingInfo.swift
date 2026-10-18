import Foundation

/// Typed, Sendable now-playing snapshot. Dictionaries exist only at the XPC boundary.
public struct NowPlayingInfo: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    public var duration: Double
    public var elapsed: Double
    public var timestamp: Date
    public var rate: Double
    public var isPlaying: Bool
    public var bundleID: String?
    public var artwork: Data?

    public init(title: String, artist: String, album: String, duration: Double, elapsed: Double,
                timestamp: Date, rate: Double, isPlaying: Bool, bundleID: String?, artwork: Data?) {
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

    /// Returns nil when both title and artist are missing or empty.
    public init?(dictionary d: [String: Any]) {
        let title = d["title"] as? String ?? ""
        let artist = d["artist"] as? String ?? ""
        if title.isEmpty && artist.isEmpty { return nil }
        self.init(
            title: title,
            artist: artist,
            album: d["album"] as? String ?? "",
            duration: (d["duration"] as? NSNumber)?.doubleValue ?? 0,
            elapsed: (d["elapsed"] as? NSNumber)?.doubleValue ?? 0,
            timestamp: Date(timeIntervalSince1970: (d["timestamp"] as? NSNumber)?.doubleValue ?? 0),
            rate: (d["rate"] as? NSNumber)?.doubleValue ?? 0,
            isPlaying: (d["isPlaying"] as? NSNumber)?.boolValue ?? false,
            bundleID: d["bundleID"] as? String,
            artwork: d["artwork"] as? Data)
    }

    /// Plist-safe dictionary; nil optionals are omitted.
    public var dictionary: [String: Any] {
        var d: [String: Any] = [
            "title": title, "artist": artist, "album": album,
            "duration": duration, "elapsed": elapsed,
            "timestamp": timestamp.timeIntervalSince1970,
            "rate": rate, "isPlaying": isPlaying,
        ]
        if let bundleID { d["bundleID"] = bundleID }
        if let artwork { d["artwork"] = artwork }
        return d
    }
}
