import Testing
import Foundation
@testable import EeeilandCore

@MainActor struct NotchEngineActivityTests {
    let s: TestScheduler; let e: NotchEngine
    init() { s = TestScheduler(); e = NotchEngine(scheduler: s) }

    @Test func mostRecentActivityWins() {
        e.setActivity(.playing, active: true); e.setActivity(.calendar, active: true)
        #expect(e.presentation.content == .live(.calendar))
        e.setActivity(.calendar, active: false)
        #expect(e.presentation.content == .live(.playing))
    }
    @Test func preferredActivityWins() {
        e.idleActivity = .playing
        e.setActivity(.playing, active: true); e.setActivity(.calendar, active: true)
        #expect(e.presentation.content == .live(.playing))
        e.idleActivity = .calendar
        #expect(e.presentation.content == .live(.calendar))
    }
    @Test func lockedAlwaysWinsAndDoesNotExpand() {
        e.setActivity(.playing, active: true); e.setActivity(.locked, active: true)
        e.idleActivity = .playing
        #expect(e.presentation.content == .live(.locked))
        e.tap(); #expect(!e.presentation.isExpanded)
        e.swipe(.up); #expect(e.presentation.content == .live(.locked))
    }
    @Test func swipeUpDismissesUntilReactivated() {
        var actions: [EngineAction] = []; e.onAction = { actions.append($0) }
        e.setActivity(.playing, active: true); e.setActivity(.calendar, active: true)
        e.swipe(.up)
        #expect(e.presentation.content == .live(.playing))
        #expect(actions == [.dismissed])
        e.setActivity(.calendar, active: true) // already active: stays dismissed
        #expect(e.presentation.content == .live(.playing))
        e.setActivity(.calendar, active: false); e.setActivity(.calendar, active: true)
        #expect(e.presentation.content == .live(.calendar))
    }
    @Test func dismissCanBeDisabled() {
        e.swipeToDismiss = false
        e.setActivity(.playing, active: true); e.swipe(.up)
        #expect(e.presentation.content == .live(.playing))
    }
    @Test func idleExpandsToHomeWhenEnabled() {
        e.expandIdle = true
        e.hoverChanged(true); s.advance(by: 0.3)
        #expect(e.presentation == .init(content: .idle, isExpanded: true, expanded: .home))
    }
    @Test func expandedViewFollowsContent() {
        e.setActivity(.calendar, active: true); e.tap()
        #expect(e.presentation.expanded == .calendar)
        e.collapse(); e.setActivity(.playing, active: true); e.tap()
        #expect(e.presentation.expanded == .nowPlaying)
    }
    @Test func swipeDownWhileExpandedCycles() {
        e.expandIdle = true
        e.setActivity(.playing, active: true); e.setActivity(.calendar, active: true)
        e.idleActivity = .playing; e.tap()
        #expect(e.presentation.expanded == .nowPlaying)
        e.swipe(.down); #expect(e.presentation.expanded == .calendar)
        e.swipe(.down); #expect(e.presentation.expanded == .home)
        e.swipe(.down); #expect(e.presentation.expanded == .nowPlaying)
    }
    @Test func endingTheExpandedActivityCollapses() {
        e.setActivity(.playing, active: true); e.setActivity(.calendar, active: true)
        e.idleActivity = .playing; e.tap(); e.swipe(.down)
        #expect(e.presentation.expanded == .calendar)
        e.setActivity(.calendar, active: false)
        #expect(!e.presentation.isExpanded && e.presentation.content == .live(.playing))
    }
    @Test func expandToSpecificView() {
        e.setActivity(.calendar, active: true)
        e.expand(to: .nowPlaying); #expect(!e.presentation.isExpanded)
        e.expand(to: .calendar); #expect(e.presentation.isExpanded && e.presentation.expanded == .calendar)
    }
    @Test func suspendedBlocksExpansion() {
        e.setActivity(.playing, active: true); e.tap(); #expect(e.presentation.isExpanded)
        e.isSuspended = true; #expect(!e.presentation.isExpanded)
        e.tap(); #expect(!e.presentation.isExpanded)
    }
    @Test func hoverExpansionCanBeDisabled() {
        e.expandOnHover = false; e.setActivity(.playing, active: true)
        e.hoverChanged(true); s.advance(by: 1); #expect(!e.presentation.isExpanded)
        e.tap(); #expect(e.presentation.isExpanded)
    }
    @Test func skipCanBeDisabled() {
        var actions: [EngineAction] = []; e.onAction = { actions.append($0) }
        e.swipeToSkip = false; e.swipe(.left); #expect(actions.isEmpty)
    }
    @Test func expandAndCollapseEmitActions() {
        var actions: [EngineAction] = []; e.addActionObserver { actions.append($0) }
        e.setActivity(.playing, active: true); e.tap(); e.collapse()
        #expect(actions == [.expanded, .collapsed])
    }
    @Test func calendarPeekIsExpandable() {
        e.quickPeek(.calendar, duration: 4); e.tap()
        #expect(e.presentation.isExpanded && e.presentation.expanded == .calendar)
    }
}

struct NewSettingsTests {
    @Test func everyFieldRoundTrips() {
        let d = UserDefaults(suiteName: "test.\(UUID())")!
        var s = Settings()
        s.idleActivity = .calendar; s.hudStyle = .tinted; s.excludedCalendarIDs = ["a", "b"]; s.weatherCity = "Oslo"
        s.eventLeadMinutes = 15; s.transportType = .transit; s.expandedBackground = .glass; s.keepAwake = true
        s.hasCompletedOnboarding = true; s.lockSounds = true; s.pillWidthOffset = 20
        s.save(to: d)
        #expect(Settings.load(from: d) == s)
    }
    @Test func clampsNewDoubles() {
        let d = UserDefaults(suiteName: "test.\(UUID())")!
        d.set(500.0, forKey: SettingsKey.eventLeadMinutes.rawValue); d.set(-1.0, forKey: SettingsKey.hudDuration.rawValue)
        let s = Settings.load(from: d)
        #expect(s.eventLeadMinutes == 60 && s.hudDuration == 0.5)
    }
    @Test func soundsMasterSwitch() {
        var s = Settings(); #expect(s.plays(s.lowBatterySound))
        s.soundsEnabled = false; #expect(!s.plays(s.lowBatterySound))
    }
}
