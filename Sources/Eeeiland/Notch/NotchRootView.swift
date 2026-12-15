import SwiftUI
import EeeilandCore

/// Root of every notch panel: the animated shape (black, or Liquid Glass when expanded and chosen),
/// top-centered in the panel, with the injected content laid out at `shapeSize` and clipped to the
/// shape, a soft shadow while expanded and an optional contrast outline.
struct NotchRootView: View {
    let viewModel: NotchViewModel
    let settings: SettingsStore
    let content: (NotchViewModel) -> AnyView

    var body: some View {
        let size = viewModel.shapeSize
        let radii = viewModel.cornerRadii
        let expanded = viewModel.presentation.isExpanded && viewModel.isVisible
        let shape = NotchShape(width: size.width, height: size.height,
                               bottomRadius: radii.bottom, topRadius: radii.top)
        let s = settings.settings
        ZStack(alignment: .top) {
            NotchBackground(shape: shape, expanded: expanded, glass: s.expandedBackground == .glass)
                .shadow(color: .black.opacity(expanded ? 0.45 : 0), radius: expanded ? 18 : 0, y: expanded ? 8 : 0)
            content(viewModel)
                .frame(width: size.width, height: size.height)
                .clipShape(shape)
            if s.contrastOutline {
                NotchShape(width: size.width, height: size.height, bottomRadius: radii.bottom,
                           topRadius: radii.top, closesTop: false)
                    .stroke(Color.white.opacity(0.14), lineWidth: 1)
            }
        }
        .frame(width: NotchLayout.panelSize.width, height: NotchLayout.panelSize.height, alignment: .top)
        .opacity(viewModel.isVisible ? 1 : 0)
        .animation(viewModel.presentation.isExpanded ? NotchAnimation.expand : NotchAnimation.collapse,
                   value: viewModel.presentation)
        .animation(NotchAnimation.visibility, value: viewModel.isVisible)
    }
}

/// Black fill; with `glass` on macOS 26+, a dark Liquid Glass fill while expanded (the collapsed
/// shape stays black so it blends with the camera housing).
private struct NotchBackground: View {
    let shape: NotchShape
    let expanded: Bool
    let glass: Bool

    var body: some View {
        if glass, #available(macOS 26, *) {
            ZStack {
                Color.clear
                    .glassEffect(.regular.tint(.black.opacity(0.55)), in: shape)
                    .overlay(shape.fill(Color.black.opacity(0.2)))
                    .environment(\.colorScheme, .dark)
                    .opacity(expanded ? 1 : 0)
                shape.fill(Color.black).opacity(expanded ? 0 : 1)
            }
        } else {
            shape.fill(Color.black)
        }
    }
}
