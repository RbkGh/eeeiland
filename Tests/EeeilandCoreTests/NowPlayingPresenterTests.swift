import Testing
import Foundation
@testable import EeeilandCore

@MainActor struct NowPlayingPresenterTests {
    let s: TestScheduler; let e: NotchEngine; let p: NowPlayingPresenter
    init() { s = TestScheduler(); e = NotchEngine(scheduler: s); p = NowPlayingPresenter(engine: e, scheduler: s) }
    @Test func newTrackPeeksThenLive() {
        p.update(track("a")); #expect(e.presentation.content == .quickPeek(.playing))
        s.advance(by: 2); #expect(e.presentation.content == .live(.playing))
    }
    @Test func sameTrackDoesNotPeekAgain() {
        p.update(track("a")); s.advance(by: 2); p.update(track("a", elapsed: 30))
        #expect(e.presentation.content == .live(.playing))
    }
    @Test func trackChangePeeks() { p.update(track("a")); s.advance(by: 2); p.update(track("b")); #expect(e.presentation.content == .quickPeek(.playing)) }
    @Test func pauseEndsAfterIdle() {
        p.update(track("a")); s.advance(by: 2); p.update(track("a", playing: false))
        s.advance(by: 4.9); #expect(e.presentation.content == .live(.playing))
        s.advance(by: 0.1); #expect(e.presentation.content == .idle)
    }
    @Test func resumeWithinIdleKeepsLive() {
        p.update(track("a")); s.advance(by: 2); p.update(track("a", playing: false)); s.advance(by: 3)
        p.update(track("a")); s.advance(by: 5); #expect(e.presentation.content == .live(.playing))
    }
    @Test func nilEndsImmediately() { p.update(track("a")); s.advance(by: 2); p.update(nil); #expect(e.presentation.content == .idle) }
    @Test func pausedRepeatedAfterIdleStaysIdle() {
        p.update(track("a")); s.advance(by: 2); p.update(track("a", playing: false)); s.advance(by: 5)
        #expect(e.presentation.content == .idle)
        p.update(track("a", playing: false)); #expect(e.presentation.content == .idle)
        s.advance(by: 10); #expect(e.presentation.content == .idle)
    }
    @Test func playAfterIdleExpiryRestoresLive() {
        p.update(track("a")); s.advance(by: 2); p.update(track("a", playing: false)); s.advance(by: 5)
        p.update(track("a", playing: false)); p.update(track("a"))
        #expect(e.presentation.content == .live(.playing))
    }
    @Test func nilCancelsPendingIdle() {
        p.update(track("a")); s.advance(by: 2); p.update(track("a", playing: false)); p.update(nil)
        p.update(track("a")); #expect(e.presentation.content == .quickPeek(.playing))
        s.advance(by: 10); #expect(e.presentation.content == .live(.playing))
    }
}
