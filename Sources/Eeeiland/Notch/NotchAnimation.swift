import SwiftUI

/// Motion tuned to feel like the iOS Dynamic Island: a bouncy, slightly overshooting grow,
/// a snappier settle, and content that fades in with a touch of blur once the shape has grown.
enum NotchAnimation {
    static let expand = Animation.spring(response: 0.42, dampingFraction: 0.78)
    static let collapse = Animation.spring(response: 0.34, dampingFraction: 0.86)
    static let contentIn = Animation.spring(response: 0.36, dampingFraction: 0.9).delay(0.08)
    static let contentOut = Animation.easeOut(duration: 0.12)
    static let visibility = Animation.easeInOut(duration: 0.25)
}

private struct BlurScale: ViewModifier {
    let blur: CGFloat
    let scale: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content
            .blur(radius: blur)
            .scaleEffect(scale, anchor: .top)
            .opacity(opacity)
    }
}

extension AnyTransition {
    /// Cross-fade for notch content: delayed blur-in, quick fade-out.
    static var notchContent: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: BlurScale(blur: 6, scale: 0.94, opacity: 0),
                                 identity: BlurScale(blur: 0, scale: 1, opacity: 1))
                .animation(NotchAnimation.contentIn),
            removal: .modifier(active: BlurScale(blur: 4, scale: 0.98, opacity: 0),
                               identity: BlurScale(blur: 0, scale: 1, opacity: 1))
                .animation(NotchAnimation.contentOut))
    }
}
