import CoreGraphics
import Observation
import EeeilandCore

/// Per-display view state: the shared engine's presentation plus this screen's notch size and
/// whether this display hides idle/live content (fullscreen app, game).
@MainActor
@Observable
final class NotchViewModel {
    var presentation: NotchPresentation
    let notchSize: CGSize
    var isHidden = false

    init(presentation: NotchPresentation, notchSize: CGSize) {
        self.presentation = presentation
        self.notchSize = notchSize
    }

    /// Content is drawn (notifications always are).
    var isVisible: Bool { HideRules.shows(presentation.content, hidden: isHidden) }
    var shapeSize: CGSize { isVisible ? NotchLayout.shapeSize(for: presentation, notch: notchSize) : notchSize }
    var cornerRadii: (bottom: CGFloat, top: CGFloat) { NotchLayout.cornerRadii(for: presentation) }
}
