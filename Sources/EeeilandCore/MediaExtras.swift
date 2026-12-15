import Foundation

public enum RepeatMode: String, Sendable, CaseIterable {
    case off, one, all

    /// Music cycles off → all → one → off, like its own repeat button.
    public var next: RepeatMode {
        switch self {
        case .off: .all
        case .all: .one
        case .one: .off
        }
    }
}

/// Player state beyond transport that only some apps expose (via AppleScript).
/// A nil field means the player does not support it.
public struct MediaExtras: Equatable, Sendable {
    public var shuffle: Bool?
    public var repeatMode: RepeatMode?
    public var liked: Bool?
    public var shareURL: URL?
    /// Spotify only knows on/off repeat; `.all` stands for "on".
    public var repeatSupportsOne: Bool

    public init(shuffle: Bool? = nil, repeatMode: RepeatMode? = nil, liked: Bool? = nil, shareURL: URL? = nil,
                repeatSupportsOne: Bool = true) {
        self.shuffle = shuffle
        self.repeatMode = repeatMode
        self.liked = liked
        self.shareURL = shareURL
        self.repeatSupportsOne = repeatSupportsOne
    }

    public var supportsShuffle: Bool { shuffle != nil }
    public var supportsRepeat: Bool { repeatMode != nil }
    public var supportsLike: Bool { liked != nil }
    public var supportsCopyLink: Bool { shareURL != nil }

    public static let musicBundleID = "com.apple.Music"
    public static let spotifyBundleID = "com.spotify.client"

    /// Parses `shuffle|||repeat|||liked|||url` as returned by the extras scripts.
    /// `bundleID` decides how repeat is read (Music: off/one/all; Spotify: true/false).
    public static func parse(_ output: String, bundleID: String) -> MediaExtras? {
        let fields = output.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "|||")
        guard fields.count >= 4 else { return nil }
        var extras = MediaExtras()
        extras.shuffle = bool(fields[0])
        if bundleID == spotifyBundleID {
            extras.repeatSupportsOne = false
            extras.repeatMode = bool(fields[1]).map { $0 ? .all : .off }
        } else {
            extras.repeatMode = RepeatMode(rawValue: fields[1].trimmingCharacters(in: .whitespaces).lowercased())
        }
        extras.liked = bool(fields[2])
        extras.shareURL = shareURL(fromSpotifyURI: fields[3]) ?? URL(string: fields[3]).flatMap {
            $0.scheme == "https" ? $0 : nil
        }
        return extras
    }

    /// `spotify:track:<id>` → `https://open.spotify.com/track/<id>`. Other URIs give nil.
    public static func shareURL(fromSpotifyURI uri: String) -> URL? {
        let parts = uri.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: ":")
        guard parts.count == 3, parts[0] == "spotify", !parts[2].isEmpty,
              ["track", "episode"].contains(parts[1]),
              parts[2].allSatisfy({ $0.isLetter || $0.isNumber }) else { return nil }
        return URL(string: "https://open.spotify.com/\(parts[1])/\(parts[2])")
    }

    /// Repeat after one press of the repeat button.
    public var nextRepeat: RepeatMode? {
        guard let repeatMode else { return nil }
        if repeatSupportsOne { return repeatMode.next }
        return repeatMode == .off ? .all : .off
    }

    private static func bool(_ s: String) -> Bool? {
        switch s.trimmingCharacters(in: .whitespaces).lowercased() {
        case "true": true
        case "false": false
        default: nil
        }
    }
}
