import AppKit
import SwiftUI
import EeeilandCore

/// SF Symbol for a mode, falling back when the name is unknown on this OS (e.g. `apple.intelligence`
/// before macOS 15.1, or a custom mode's symbol).
@MainActor
enum FocusSymbol {
    static func name(for mode: FocusMode) -> String {
        NSImage(systemSymbolName: mode.symbol, accessibilityDescription: nil) != nil ? mode.symbol : "moon.fill"
    }

    /// The tint the system uses for each built-in mode.
    static func tint(for mode: FocusMode) -> Color {
        let suffix = mode.identifier.split(separator: ".").last.map(String.init) ?? ""
        switch suffix {
        case "default", "reduce-interruptions": return Color(red: 0.37, green: 0.36, blue: 0.90)  // indigo
        case "sleep": return Color(red: 0.20, green: 0.78, blue: 0.75)                            // teal
        case "driving": return Color(red: 1.00, green: 0.62, blue: 0.04)                          // orange
        case "workout": return Color(red: 0.19, green: 0.82, blue: 0.35)                          // green
        case "mindfulness": return Color(red: 0.39, green: 0.82, blue: 1.00)                      // cyan
        case "reading": return Color(red: 1.00, green: 0.58, blue: 0.00)                          // orange
        case "personal": return Color(red: 0.75, green: 0.35, blue: 0.95)                         // purple
        case "work": return Color(red: 0.35, green: 0.68, blue: 1.00)                             // blue
        case "gaming": return Color(red: 0.25, green: 0.60, blue: 1.00)                           // blue
        default: return Color(red: 0.37, green: 0.36, blue: 0.90)
        }
    }
}

/// `.focus(mode, on)` notification: tinted mode glyph left, mode name and "On"/"Off" right.
struct FocusNotificationView: View {
    let kind: NotificationKind
    let notchWidth: CGFloat
    @State private var appeared = false

    var body: some View {
        if case let .focus(mode, on) = kind {
            HStack(spacing: 0) {
                Image(systemName: FocusSymbol.name(for: mode))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(on ? FocusSymbol.tint(for: mode) : .white.opacity(0.45))
                    .symbolEffect(.bounce, value: appeared)
                    .onAppear { appeared = true }
                    .frame(maxWidth: .infinity)
                Spacer().frame(width: notchWidth)
                VStack(spacing: 0) {
                    Text(mode.name)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(on ? "On" : "Off")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(on ? 0.7 : 0.5))
                }
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// `.live(.locked)`: lock glyph in the left wing; a small dot balances the right wing.
/// The shape is notch + 56, so each wing is about 28 pt.
struct LockedActivityView: View {
    let notchSize: CGSize

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "lock.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
            Spacer().frame(width: notchSize.width)
            Circle()
                .fill(.white.opacity(0.35))
                .frame(width: 5, height: 5)
                .frame(maxWidth: .infinity)
        }
    }
}

/// `.unlocked` and `.keepAwake(on)` notifications.
struct SystemStateNotificationView: View {
    let kind: NotificationKind
    let notchWidth: CGFloat
    @State private var opened = false

    var body: some View {
        HStack(spacing: 0) {
            glyph
                .font(.system(size: 14, weight: .semibold))
                .frame(maxWidth: .infinity)
            Spacer().frame(width: notchWidth)
            text
                .lineLimit(1)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var glyph: some View {
        switch kind {
        case .unlocked:
            // Starts as a closed lock and springs open.
            Image(systemName: opened ? "lock.open.fill" : "lock.fill")
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(.white)
                .scaleEffect(opened ? 1 : 0.85)
                .onAppear {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.6).delay(0.05)) { opened = true }
                }
        case let .keepAwake(on):
            Image(systemName: "cup.and.saucer.fill")
                .foregroundStyle(on ? Color(red: 1.0, green: 0.72, blue: 0.35) : .white.opacity(0.45))
                .symbolEffect(.bounce, value: opened)
                .onAppear { opened = true }
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var text: some View {
        switch kind {
        case .unlocked:
            Text("Unlocked")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
        case let .keepAwake(on):
            VStack(spacing: 0) {
                Text("Keep Awake")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                Text(on ? "On" : "Off")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(on ? 0.7 : 0.5))
            }
        default:
            EmptyView()
        }
    }
}
