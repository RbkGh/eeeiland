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

/// Routes each presentation case to its view. Extra dependencies (managers) are stored properties passed in from the `AppDelegate` content closure.
struct NotchContentView: View {
    let viewModel: NotchViewModel
    let media: MediaManager
    let waveform: WaveformManager

    var body: some View {
        switch viewModel.presentation.content {
        case .idle:
            EmptyView()
        case .notification(let kind):
            switch kind {
            case .volume, .brightness:
                HUDView(kind: kind, notchWidth: viewModel.notchSize.width)
            case .charging, .lowBattery, .lowPowerMode:
                BatteryNotificationView(kind: kind, notchWidth: viewModel.notchSize.width)
            case .deviceConnected, .deviceDisconnected:
                DeviceNotificationView(kind: kind, notchWidth: viewModel.notchSize.width)
            }
        case .quickPeek(.playing):
            mediaView(collapsed: .peek)
        case .live(.playing):
            mediaView(collapsed: .compact)
        case .quickPeek(.none), .live(.none):
            EmptyView()
        }
    }

    @ViewBuilder
    private func mediaView(collapsed style: MediaCompactView.Style) -> some View {
        if let track = media.track {
            if viewModel.presentation.isExpanded {
                MediaExpandedView(track: track, media: media, notchHeight: viewModel.notchSize.height)
            } else {
                MediaCompactView(track: track, notchSize: viewModel.notchSize, style: style, waveform: waveform)
            }
        }
    }
}
