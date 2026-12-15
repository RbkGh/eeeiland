import Testing
import Foundation
import CoreGraphics
@testable import EeeilandCore

struct HideRulesTests {
    @Test func fullscreenHidesOnlyWhenEnabled() {
        var s = Settings()
        s.hideInFullscreen = true
        #expect(HideRules.isHidden(settings: s, frontmostFullscreenOnScreen: true, frontmostIsGame: false))
        #expect(!HideRules.isHidden(settings: s, frontmostFullscreenOnScreen: false, frontmostIsGame: false))
        s.hideInFullscreen = false
        #expect(!HideRules.isHidden(settings: s, frontmostFullscreenOnScreen: true, frontmostIsGame: false))
    }

    @Test func gamesHideOnlyWhenEnabled() {
        var s = Settings()
        s.hideWhileGaming = false
        #expect(!HideRules.isHidden(settings: s, frontmostFullscreenOnScreen: false, frontmostIsGame: true))
        s.hideWhileGaming = true
        #expect(HideRules.isHidden(settings: s, frontmostFullscreenOnScreen: false, frontmostIsGame: true))
    }

    @Test func notificationsShowWhileHidden() {
        #expect(HideRules.shows(.notification(.volume(level: 0.5, muted: false)), hidden: true))
        #expect(!HideRules.shows(.live(.playing), hidden: true))
        #expect(!HideRules.shows(.idle, hidden: true))
        #expect(!HideRules.shows(.quickPeek(.playing), hidden: true))
        #expect(HideRules.shows(.live(.playing), hidden: false))
    }

    @Test func gameCategory() {
        #expect(HideRules.isGameCategory("public.app-category.games"))
        #expect(HideRules.isGameCategory("public.app-category.action-games"))
        #expect(!HideRules.isGameCategory("public.app-category.music"))
        #expect(!HideRules.isGameCategory(nil))
    }

    @Test func windowCoverage() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        #expect(HideRules.covers(window: screen, screen: screen))
        // Fullscreen below the camera housing.
        #expect(HideRules.covers(window: CGRect(x: 0, y: 38, width: 1512, height: 944), screen: screen, topInset: 38))
        #expect(!HideRules.covers(window: CGRect(x: 0, y: 38, width: 1512, height: 944), screen: screen))
        // Same frame under a visible menu bar (window filled with the Dock hidden).
        #expect(!HideRules.covers(window: CGRect(x: 0, y: 38, width: 1512, height: 944), screen: screen, topInset: 38,
                                  menuBarVisible: true))
        #expect(HideRules.covers(window: screen, screen: screen, topInset: 38, menuBarVisible: true))
        // Maximized window under the menu bar and above the Dock.
        #expect(!HideRules.covers(window: CGRect(x: 0, y: 38, width: 1512, height: 880), screen: screen, topInset: 38))
        // Second display to the right.
        let second = CGRect(x: 1512, y: -200, width: 2560, height: 1440)
        #expect(HideRules.covers(window: second, screen: second))
        #expect(!HideRules.covers(window: second, screen: screen))
    }
}
