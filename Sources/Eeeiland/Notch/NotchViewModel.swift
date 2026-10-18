import CoreGraphics
import Observation
import EeeilandCore

/// Per-display view state: the shared engine's presentation plus this screen's notch size.
@MainActor
@Observable
final class NotchViewModel {
    var presentation: NotchPresentation
    let notchSize: CGSize

    init(presentation: NotchPresentation, notchSize: CGSize) {
        self.presentation = presentation
        self.notchSize = notchSize
    }

    var shapeSize: CGSize { NotchLayout.shapeSize(for: presentation, notch: notchSize) }
    var cornerRadii: (bottom: CGFloat, top: CGFloat) { NotchLayout.cornerRadii(for: presentation) }
}
