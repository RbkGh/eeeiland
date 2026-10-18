import SwiftUI
import EeeilandCore

/// Root of every notch panel: the black animated shape, top-centered in the 640×260 panel,
/// with the injected content laid out at `shapeSize` and clipped to the shape.
struct NotchRootView: View {
    let viewModel: NotchViewModel
    let content: (NotchViewModel) -> AnyView

    var body: some View {
        let size = viewModel.shapeSize
        let radii = viewModel.cornerRadii
        let shape = NotchShape(width: size.width, height: size.height,
                               bottomRadius: radii.bottom, topRadius: radii.top)
        ZStack(alignment: .top) {
            shape.fill(Color.black)
            content(viewModel)
                .frame(width: size.width, height: size.height)
        }
        .frame(width: NotchLayout.panelSize.width, height: NotchLayout.panelSize.height, alignment: .top)
        .clipShape(shape)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: viewModel.presentation)
    }
}

/// Routes each presentation case to its view. Idle/live/quick-peek and battery notifications are empty until
/// media (Task 12) and battery (Task 13) views are added; extra dependencies (managers)
/// become stored properties passed in from the `AppDelegate` content closure.
struct NotchContentView: View {
    let viewModel: NotchViewModel

    var body: some View {
        switch viewModel.presentation.content {
        case .idle:
            EmptyView()
        case .notification(let kind):
            switch kind {
            case .volume, .brightness:
                HUDView(kind: kind, notchWidth: viewModel.notchSize.width)
            case .charging, .lowBattery, .lowPowerMode:
                EmptyView()
            }
        case .quickPeek:
            EmptyView()
        case .live:
            EmptyView()
        }
    }
}
