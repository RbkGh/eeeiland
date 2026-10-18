import Testing
@testable import EeeilandCore

@MainActor struct NotchEngineInteractionTests {
    let s: TestScheduler; let e: NotchEngine
    init() { s = TestScheduler(); e = NotchEngine(scheduler: s) }

    @Test func hoverExpandsAfterDelay() {
        e.setLiveActivity(.playing); e.hoverChanged(true)
        s.advance(by: 0.29); #expect(!e.presentation.isExpanded)
        s.advance(by: 0.01); #expect(e.presentation.isExpanded)
    }
    @Test func hoverDelayIsConfigurable() {
        e.hoverDelay = 1.0; e.setLiveActivity(.playing); e.hoverChanged(true)
        s.advance(by: 0.5); #expect(!e.presentation.isExpanded)
        s.advance(by: 0.5); #expect(e.presentation.isExpanded)
    }
    @Test func hoverOnIdleDoesNotExpand() {
        e.hoverChanged(true); s.advance(by: 1); #expect(e.presentation == .init(content: .idle, isExpanded: false))
    }
    @Test func exitBeforeDelayCancelsExpansion() {
        e.setLiveActivity(.playing); e.hoverChanged(true); s.advance(by: 0.1)
        e.hoverChanged(false); s.advance(by: 1); #expect(!e.presentation.isExpanded)
    }
    @Test func exitCollapsesAfterPointTwoAndReentryCancels() {
        e.setLiveActivity(.playing); e.tap(); #expect(e.presentation.isExpanded)
        e.hoverChanged(false); s.advance(by: 0.1); e.hoverChanged(true)
        s.advance(by: 0.5); #expect(e.presentation.isExpanded)
        e.hoverChanged(false); s.advance(by: 0.2); #expect(!e.presentation.isExpanded)
    }
    @Test func tapOnIdleDoesNothing() { e.tap(); #expect(!e.presentation.isExpanded) }
    @Test func swipeDownExpandsSwipeUpCollapses() {
        e.setLiveActivity(.playing); e.swipe(.down); #expect(e.presentation.isExpanded)
        e.swipe(.up); #expect(!e.presentation.isExpanded)
    }
    @Test func horizontalSwipesEmitSkipActions() {
        var actions: [EngineAction] = []; e.onAction = { actions.append($0) }
        e.swipe(.left); e.swipe(.right)
        #expect(actions == [.skipNext, .skipPrevious])
    }
    @Test func quickPeekCanExpand() {
        e.quickPeek(.playing, duration: 2); e.tap()
        #expect(e.presentation == .init(content: .quickPeek(.playing), isExpanded: true))
    }
    @Test func notificationTakesOverThenExpansionResumes() {
        e.setLiveActivity(.playing); e.tap()
        e.present(.volume(level: 0.5, muted: false), duration: 1.5)
        #expect(e.presentation == .init(content: .notification(.volume(level: 0.5, muted: false)), isExpanded: false))
        s.advance(by: 1.5)
        #expect(e.presentation == .init(content: .live(.playing), isExpanded: true))
    }
    @Test func liveActivityEndingCollapses() {
        e.setLiveActivity(.playing); e.tap()
        e.setLiveActivity(.none); #expect(e.presentation == .init(content: .idle, isExpanded: false))
        e.setLiveActivity(.playing); #expect(!e.presentation.isExpanded)
    }
    @Test func collapseCollapses() {
        e.setLiveActivity(.playing); e.tap(); e.collapse(); #expect(!e.presentation.isExpanded)
    }
    @Test func expiredPeekDoesNotLeaveStaleExpansion() {
        e.quickPeek(.playing, duration: 2); e.tap()
        s.advance(by: 2)
        #expect(e.presentation == .init(content: .idle, isExpanded: false))
        e.setLiveActivity(.playing); #expect(!e.presentation.isExpanded)
    }
}
