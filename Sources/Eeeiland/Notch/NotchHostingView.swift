import AppKit
import SwiftUI

/// Hosting view that is transparent to clicks outside `interactiveRect` so they reach
/// whatever is underneath the panel.
final class NotchHostingView<Content: View>: NSHostingView<Content> {
    /// Current shape frame in this view's coordinates.
    var interactiveRect: CGRect = .zero
    var onMouseDown: ((NSEvent) -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = superview.map { convert(point, from: $0) } ?? point
        guard interactiveRect.contains(local) else { return nil }
        return super.hitTest(point)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        onMouseDown?(event)
        super.mouseDown(with: event)
    }

    /// Shape frame for `size`, horizontally centered and pinned to the top edge.
    func shapeRect(for size: CGSize) -> CGRect {
        let x = (bounds.width - size.width) / 2
        let y = isFlipped ? 0 : bounds.height - size.height
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }
}
