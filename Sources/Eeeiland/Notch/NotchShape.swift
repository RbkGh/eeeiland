import SwiftUI

/// Notch silhouette drawn top-centered in its rect: concave "ears" of `topRadius` flaring
/// into the menu bar at both top corners, and rounded bottom corners of `bottomRadius`.
/// `width` includes the ears.
struct NotchShape: Shape {
    var width: CGFloat
    var height: CGFloat
    var bottomRadius: CGFloat
    var topRadius: CGFloat
    /// False leaves the top edge open, for stroking only the visible outline.
    var closesTop = true

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(width, height), AnimatablePair(bottomRadius, topRadius)) }
        set {
            width = newValue.first.first
            height = newValue.first.second
            bottomRadius = newValue.second.first
            topRadius = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let top = max(0, min(topRadius, width / 4, height / 2))
        let bottom = max(0, min(bottomRadius, (width - 2 * top) / 2, height - top))
        let left = rect.midX - width / 2
        let right = rect.midX + width / 2
        let minY = rect.minY
        let maxY = rect.minY + height

        var p = Path()
        p.move(to: CGPoint(x: left, y: minY))
        p.addQuadCurve(to: CGPoint(x: left + top, y: minY + top), control: CGPoint(x: left + top, y: minY))
        p.addLine(to: CGPoint(x: left + top, y: maxY - bottom))
        p.addQuadCurve(to: CGPoint(x: left + top + bottom, y: maxY), control: CGPoint(x: left + top, y: maxY))
        p.addLine(to: CGPoint(x: right - top - bottom, y: maxY))
        p.addQuadCurve(to: CGPoint(x: right - top, y: maxY - bottom), control: CGPoint(x: right - top, y: maxY))
        p.addLine(to: CGPoint(x: right - top, y: minY + top))
        p.addQuadCurve(to: CGPoint(x: right, y: minY), control: CGPoint(x: right - top, y: minY))
        if closesTop { p.closeSubpath() }
        return p
    }
}
