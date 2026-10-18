import Testing
import Foundation
@testable import EeeilandCore

struct AppleScriptTrackParserTests {
    let now = Date(timeIntervalSince1970: 5)
    @Test func parsesPlaying() {
        #expect(AppleScriptTrackParser.parse("playing|||Song|||Artist|||Album|||215.5|||12.25", bundleID: "com.apple.Music", now: now)
            == Track(title: "Song", artist: "Artist", album: "Album", duration: 215.5, elapsed: 12.25, timestamp: now, rate: 1, isPlaying: true, bundleID: "com.apple.Music"))
    }
    @Test func pausedHasZeroRate() {
        let t = AppleScriptTrackParser.parse("paused|||S|||A|||B|||10|||1", bundleID: "x", now: now)
        #expect(t?.isPlaying == false && t?.rate == 0)
    }
    @Test func commaDecimals() { #expect(AppleScriptTrackParser.parse("playing|||S|||A|||B|||215,5|||1,5", bundleID: "x", now: now)?.duration == 215.5) }
    @Test func stoppedAndMalformed() {
        #expect(AppleScriptTrackParser.parse("stopped", bundleID: "x", now: now) == nil)
        #expect(AppleScriptTrackParser.parse("playing|||S", bundleID: "x", now: now) == nil)
    }
}
