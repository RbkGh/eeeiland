import Testing
import Foundation
@testable import EeeilandShared

struct NowPlayingInfoTests {
    let sample = NowPlayingInfo(title: "T", artist: "A", album: "B", duration: 100, elapsed: 5,
        timestamp: Date(timeIntervalSince1970: 1234.5), rate: 1, isPlaying: true, bundleID: "com.spotify.client", artwork: Data([1, 2]))
    @Test func roundTrips() { #expect(NowPlayingInfo(dictionary: sample.dictionary) == sample) }
    @Test func dictionaryIsPlistSafe() {
        #expect(PropertyListSerialization.propertyList(sample.dictionary, isValidFor: .binary))
    }
    @Test func missingOptionalsDefault() {
        let i = NowPlayingInfo(dictionary: ["title": "T"])
        #expect(i?.artist == "" && i?.duration == 0 && i?.isPlaying == false && i?.artwork == nil && i?.bundleID == nil)
    }
    @Test func emptyIsNil() { #expect(NowPlayingInfo(dictionary: [:]) == nil); #expect(NowPlayingInfo(dictionary: ["title": ""]) == nil) }
}

struct NowPlayingXPCTests {
    @Test func interfacesBuild() {
        _ = NowPlayingXPC.helperInterface()
        let c = NowPlayingXPC.clientInterface()
        let allowed = c.classes(for: #selector(NowPlayingClientProtocol.nowPlayingChanged(_:)), argumentIndex: 0, ofReply: false)
        #expect(allowed.count == 5)
    }
}
