import Testing
import Foundation
@testable import EeeilandCore

struct MediaExtrasTests {
    @Test func parsesMusic() {
        let e = MediaExtras.parse("true|||one|||false|||", bundleID: MediaExtras.musicBundleID)
        #expect(e == MediaExtras(shuffle: true, repeatMode: .one, liked: false, shareURL: nil))
        #expect(e?.supportsCopyLink == false)
        #expect(e?.supportsLike == true)
    }

    @Test func parsesSpotify() {
        let e = MediaExtras.parse("false|||true||||||spotify:track:4uLU6hMCjMI75M1A2tKUQC", bundleID: MediaExtras.spotifyBundleID)
        #expect(e?.shuffle == false)
        #expect(e?.repeatMode == .all)
        #expect(e?.liked == nil)
        #expect(e?.shareURL == URL(string: "https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC"))
        #expect(e?.repeatSupportsOne == false)
    }

    @Test func rejectsMalformed() {
        #expect(MediaExtras.parse("true|||off", bundleID: MediaExtras.musicBundleID) == nil)
        #expect(MediaExtras.parse("x|||y|||z|||w", bundleID: MediaExtras.musicBundleID) == MediaExtras())
    }

    @Test func spotifyLinks() {
        #expect(MediaExtras.shareURL(fromSpotifyURI: "spotify:episode:abc123")?.absoluteString == "https://open.spotify.com/episode/abc123")
        #expect(MediaExtras.shareURL(fromSpotifyURI: "spotify:local:a:b:c:1") == nil)
        #expect(MediaExtras.shareURL(fromSpotifyURI: "spotify:track:") == nil)
        #expect(MediaExtras.shareURL(fromSpotifyURI: "spotify:track:a/b") == nil)
    }

    @Test func repeatCycles() {
        #expect(MediaExtras(repeatMode: .off).nextRepeat == .all)
        #expect(MediaExtras(repeatMode: .all).nextRepeat == .one)
        #expect(MediaExtras(repeatMode: .one).nextRepeat == .off)
        #expect(MediaExtras(repeatMode: .all, repeatSupportsOne: false).nextRepeat == .off)
        #expect(MediaExtras(repeatMode: .off, repeatSupportsOne: false).nextRepeat == .all)
        #expect(MediaExtras().nextRepeat == nil)
    }
}
