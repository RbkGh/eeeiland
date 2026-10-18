import AppKit
import SwiftUI
import EeeilandCore

/// One notch on one screen: its panel, hosting view, view model and interaction.
@MainActor
final class NotchController {
    let screenFrame: CGRect
    let hideFromCapture: Bool
    private let panel: NotchPanel
    private let viewModel: NotchViewModel
    private let hostingView: NotchHostingView<NotchRootView>
    private var interaction: NotchInteraction?

    init(screen: NSScreen, engine: NotchEngine, hideFromCapture: Bool,
         content: @escaping (NotchViewModel) -> AnyView) {
        screenFrame = screen.frame
        self.hideFromCapture = hideFromCapture
        let notch = NotchLayout.notchRect(screenFrame: screen.frame,
                                          leftArea: screen.auxiliaryTopLeftArea,
                                          rightArea: screen.auxiliaryTopRightArea,
                                          topInset: screen.safeAreaInsets.top)
        viewModel = NotchViewModel(presentation: engine.presentation, notchSize: notch.size)
        panel = NotchPanel(screen: screen, hideFromCapture: hideFromCapture)
        hostingView = NotchHostingView(rootView: NotchRootView(viewModel: viewModel, content: content))
        hostingView.sizingOptions = []
        hostingView.frame = NSRect(origin: .zero, size: NotchLayout.panelSize)
        panel.contentView = hostingView
        hostingView.interactiveRect = hostingView.shapeRect(for: viewModel.shapeSize)

        let interaction = NotchInteraction(view: hostingView, engine: engine) { [weak hostingView] in
            hostingView?.interactiveRect ?? .zero
        }
        hostingView.onMouseDown = { [weak interaction] event in interaction?.mouseDown(at: event) }
        self.interaction = interaction
        panel.orderFrontRegardless()
        interaction.refreshHover()
    }

    func update(_ presentation: NotchPresentation) {
        viewModel.presentation = presentation
        hostingView.interactiveRect = hostingView.shapeRect(for: viewModel.shapeSize)
        interaction?.refreshHover()
    }

    func close() {
        interaction?.invalidate()
        interaction = nil
        panel.orderOut(nil)
        panel.close()
    }
}
