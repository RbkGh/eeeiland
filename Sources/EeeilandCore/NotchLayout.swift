import Foundation
// CoreGraphics only for geometry value types: with Foundation alone, release-mode cross-module
// optimisation crashes the Swift 6.3 compiler when the app inlines these functions
// (deserialization failure resolving CGPoint.x via CoreFoundation).
import CoreGraphics

public enum NotchLayout {
    public static let pillSize = CGSize(width: 185, height: 32)
    public static let panelSize = CGSize(width: 680, height: 280)
    public static let expandedSize = CGSize(width: 520, height: 180)

    /// left/right = NSScreen.auxiliaryTopLeftArea/RightArea in screen coordinates; nil → simulated pill.
    /// Uses origin/size arithmetic (kept from the Foundation-only version; behaviour is covered by tests).
    public static func notchRect(screenFrame: CGRect, leftArea: CGRect?, rightArea: CGRect?, topInset: CGFloat,
                                 pill: CGSize = pillSize) -> CGRect {
        if let left = leftArea, let right = rightArea {
            let leftMaxX = left.origin.x + left.size.width
            return CGRect(origin: CGPoint(x: leftMaxX, y: screenFrame.origin.y + screenFrame.size.height - topInset),
                          size: CGSize(width: right.origin.x - leftMaxX, height: topInset))
        }
        let midX = screenFrame.origin.x + screenFrame.size.width / 2
        return CGRect(origin: CGPoint(x: midX - pill.width / 2,
                                      y: screenFrame.origin.y + screenFrame.size.height - pill.height),
                      size: pill)
    }

    public static func shapeSize(for p: NotchPresentation, notch: CGSize) -> CGSize {
        if p.isExpanded { return expandedSize(for: p.expanded) }
        switch p.content {
        case .idle, .quickPeek(.none), .live(.none):
            return notch
        case .notification, .quickPeek(.playing), .quickPeek(.calendar):
            return CGSize(width: notch.width + 220, height: notch.height)
        case .live(.playing):
            return CGSize(width: notch.width + 80, height: notch.height)
        case .live(.calendar):
            return CGSize(width: notch.width + 160, height: notch.height)
        case .live(.locked):
            return CGSize(width: notch.width + 56, height: notch.height)
        }
    }

    public static func expandedSize(for activity: ExpandedActivity) -> CGSize {
        switch activity {
        case .nowPlaying: expandedSize
        case .home, .calendar: CGSize(width: 580, height: 196)
        }
    }

    public static func cornerRadii(for p: NotchPresentation) -> (bottom: CGFloat, top: CGFloat) {
        p.isExpanded ? (bottom: 32, top: 14) : (bottom: 10, top: 6)
    }

    /// The simulated pill for displays without a notch, adjusted by the user's offsets.
    public static func adjustedPill(widthOffset: Double, heightOffset: Double) -> CGSize {
        CGSize(width: max(120, pillSize.width + widthOffset), height: max(22, pillSize.height + heightOffset))
    }
}

public struct ScreenInfo: Equatable, Sendable {
    public let id: UInt32
    public let isBuiltIn: Bool
    public let isMain: Bool

    public init(id: UInt32, isBuiltIn: Bool, isMain: Bool) {
        self.id = id
        self.isBuiltIn = isBuiltIn
        self.isMain = isMain
    }
}

public enum DisplaySelector {
    public static func select(_ choice: DisplayChoice, from screens: [ScreenInfo]) -> [UInt32] {
        switch choice {
        case .builtIn:
            if let builtIn = screens.first(where: \.isBuiltIn) { return [builtIn.id] }
            return screens.first(where: \.isMain).map { [$0.id] } ?? []
        case .main:
            return screens.first(where: \.isMain).map { [$0.id] } ?? []
        case .all:
            return screens.map(\.id)
        }
    }
}
