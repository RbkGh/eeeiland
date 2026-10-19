import Testing
@testable import EeeilandCore

@MainActor struct WaveformPolicyTests {
    let s: TestScheduler; let p: WaveformPolicy
    init() { s = TestScheduler(); p = WaveformPolicy(scheduler: s) }
    let live = NotchPresentation(content: .live(.playing), isExpanded: false)
    let idle = NotchPresentation(content: .idle, isExpanded: false)
    @Test func wantedImmediately() {
        var calls: [Bool] = []; p.onWantedChange = { calls.append($0) }
        p.update(enabled: true, presentation: live, isPlaying: true)
        #expect(p.isCaptureWanted && calls == [true])
    }
    @Test func notWantedWhenDisabledOrPausedOrHUD() {
        p.update(enabled: false, presentation: live, isPlaying: true); #expect(!p.isCaptureWanted)
        p.update(enabled: true, presentation: live, isPlaying: false); #expect(!p.isCaptureWanted)
        p.update(enabled: true, presentation: .init(content: .notification(.lowPowerMode), isExpanded: false), isPlaying: true)
        #expect(!p.isCaptureWanted)
    }
    @Test func stopsAfterGrace() {
        p.update(enabled: true, presentation: live, isPlaying: true)
        p.update(enabled: true, presentation: idle, isPlaying: false)
        s.advance(by: 1.9); #expect(p.isCaptureWanted)
        s.advance(by: 0.1); #expect(!p.isCaptureWanted)
    }
    @Test func briefUnwantCancelledWithinGrace() {
        var calls: [Bool] = []; p.onWantedChange = { calls.append($0) }
        p.update(enabled: true, presentation: live, isPlaying: true)
        p.update(enabled: true, presentation: live, isPlaying: false); s.advance(by: 1)
        p.update(enabled: true, presentation: live, isPlaying: true); s.advance(by: 5)
        #expect(p.isCaptureWanted && calls == [true])
    }
    @Test func expandedAndPeekCount() {
        p.update(enabled: true, presentation: .init(content: .quickPeek(.playing), isExpanded: true), isPlaying: true)
        #expect(p.isCaptureWanted)
    }
}
