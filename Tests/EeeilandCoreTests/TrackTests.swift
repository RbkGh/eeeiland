import Testing
import Foundation
@testable import EeeilandCore

func track(_ t: String, playing: Bool = true, duration: TimeInterval = 200, elapsed: TimeInterval = 10, at: Date = .init(timeIntervalSince1970: 1000)) -> Track {
    Track(title: t, artist: "A", album: "B", duration: duration, elapsed: elapsed, timestamp: at, rate: playing ? 1 : 0, isPlaying: playing)
}
struct TrackTests {
    let t0 = Date(timeIntervalSince1970: 1000)
    @Test func liveElapsed() { #expect(track("x").elapsed(at: t0.addingTimeInterval(5)) == 15) }
    @Test func pausedElapsedFrozen() { #expect(track("x", playing: false).elapsed(at: t0.addingTimeInterval(5)) == 10) }
    @Test func cappedAtDuration() { #expect(track("x").elapsed(at: t0.addingTimeInterval(500)) == 200) }
    @Test func unknownDurationNotCapped() {
        let s = track("x", duration: 0)
        #expect(s.elapsed(at: t0.addingTimeInterval(5)) == 15); #expect(s.progress(at: t0) == 0)
    }
    @Test func progress() { #expect(track("x", elapsed: 50).progress(at: t0) == 0.25) }
}
