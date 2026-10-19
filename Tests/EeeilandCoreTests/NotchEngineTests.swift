import Testing
@testable import EeeilandCore

@MainActor struct NotchEngineTests {
    let s: TestScheduler; let e: NotchEngine
    init() { s = TestScheduler(); e = NotchEngine(scheduler: s) }

    @Test func idleByDefault() { #expect(e.presentation == .init(content: .idle, isExpanded: false)) }

    @Test func notificationBeatsLiveThenRestores() {
        e.setLiveActivity(.playing)
        e.present(.charging(level: 0.5), duration: 2.5)
        #expect(e.presentation.content == .notification(.charging(level: 0.5)))
        s.advance(by: 2.5)
        #expect(e.presentation.content == .live(.playing))
    }

    @Test func peekBeatsLiveAndResumesAfterNotification() {
        e.setLiveActivity(.playing)
        e.quickPeek(.playing, duration: 2)
        #expect(e.presentation.content == .quickPeek(.playing))
        e.present(.volume(level: 0.5, muted: false), duration: 1.5)
        s.advance(by: 1.5); #expect(e.presentation.content == .quickPeek(.playing))
        s.advance(by: 0.5); #expect(e.presentation.content == .live(.playing))
    }

    @Test func peekThatExpiredUnderNotificationDoesNotReturn() {
        e.setLiveActivity(.playing)
        e.quickPeek(.playing, duration: 2)
        e.present(.charging(level: 0.4), duration: 3)
        s.advance(by: 3); #expect(e.presentation.content == .live(.playing))
    }

    @Test func sameFamilyHUDCoalescesAndExtends() {
        e.present(.volume(level: 0.5, muted: false), duration: 1.5)
        s.advance(by: 1)
        e.present(.volume(level: 0.6, muted: false), duration: 1.5)
        #expect(e.presentation.content == .notification(.volume(level: 0.6, muted: false)))
        s.advance(by: 1); #expect(e.presentation.content == .notification(.volume(level: 0.6, muted: false)))
        s.advance(by: 0.6); #expect(e.presentation.content == .idle)
    }

    @Test func staleTimerOfReplacedNotificationIsIgnored() {
        e.present(.volume(level: 0.5, muted: false), duration: 1.5)
        s.advance(by: 1)
        e.present(.brightness(level: 0.3), duration: 1.5)
        s.advance(by: 1); #expect(e.presentation.content == .notification(.brightness(level: 0.3)))
        s.advance(by: 0.5); #expect(e.presentation.content == .idle)
    }

    @Test func onChangeFiresOnlyOnRealChange() {
        var count = 0; e.onChange = { _ in count += 1 }
        e.setLiveActivity(.playing); e.setLiveActivity(.playing)
        #expect(count == 1)
    }

    @Test func observersCalledOnRealChangeOnly() {
        var a = 0, b = 0, viaOnChange = 0
        e.onChange = { _ in viaOnChange += 1 }
        e.addObserver { _ in a += 1 }
        let idB = e.addObserver { _ in b += 1 }
        e.setLiveActivity(.playing); e.setLiveActivity(.playing)
        #expect(a == 1 && b == 1 && viaOnChange == 1)
        e.removeObserver(idB)
        e.setLiveActivity(.none)
        #expect(a == 2 && b == 1 && viaOnChange == 2)
    }
}
