import Foundation
// CoreGraphics only for geometry value types (see NotchLayout).
import CoreGraphics

/// Decides when the notch hides its idle and live content (fullscreen apps, games).
/// Notifications (HUD, battery, devices…) always show, hidden or not.
public enum HideRules {
    /// Whether one display hides its idle/live content.
    public static func isHidden(settings: Settings, frontmostFullscreenOnScreen: Bool, frontmostIsGame: Bool) -> Bool {
        (settings.hideInFullscreen && frontmostFullscreenOnScreen) || (settings.hideWhileGaming && frontmostIsGame)
    }

    /// Whether `content` is drawn on a display whose hidden state is `hidden`.
    public static func shows(_ content: NotchContent, hidden: Bool) -> Bool {
        if case .notification = content { return true }
        return !hidden
    }

    /// `LSApplicationCategoryType` of a game: `public.app-category.games` or any `…-games` subcategory.
    public static func isGameCategory(_ category: String?) -> Bool {
        guard let category else { return false }
        return category.lowercased().contains("games")
    }

    /// True when `window` covers `screen`. Both rects are in the same (CG, top-left origin) space.
    /// On a display with a camera housing, fullscreen windows may sit below it, so the top may be
    /// inset by `topInset`; that only counts while the menu bar is hidden, since a window filling
    /// the space under a visible menu bar (Dock hidden) is not fullscreen.
    public static func covers(window: CGRect, screen: CGRect, topInset: CGFloat = 0, menuBarVisible: Bool = false,
                              tolerance: CGFloat = 1) -> Bool {
        func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) <= tolerance }
        guard near(window.minX, screen.minX), near(window.maxX, screen.maxX), near(window.maxY, screen.maxY) else {
            return false
        }
        return near(window.minY, screen.minY) || (topInset > 0 && !menuBarVisible && near(window.minY, screen.minY + topInset))
    }
}
