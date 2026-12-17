import AppKit
import SwiftUI
import EeeilandCore

/// One notch on one screen: its panel, hosting view, view model and interaction.
@MainActor
final class NotchController {
    /// Settings that require a new panel when they change.
    struct Config: Hashable {
        var hideFromCapture: Bool
        var forceSimulatedNotch: Bool
        var pillWidthOffset: Double
        var pillHeightOffset: Double

        init(_ s: EeeilandCore.Settings) {
            hideFromCapture = s.hideFromScreenCapture
            forceSimulatedNotch = s.forceSimulatedNotch
            pillWidthOffset = s.pillWidthOffset
            pillHeightOffset = s.pillHeightOffset
        }
    }

    let screenFrame: CGRect
    let config: Config
    let panel: NotchPanel
    private let viewModel: NotchViewModel
    private let hostingView: NotchHostingView<NotchRootView>
    private var interaction: NotchInteraction?

    var isHidden: Bool {
        get { viewModel.isHidden }
        set {
            guard newValue != viewModel.isHidden else { return }
            viewModel.isHidden = newValue
            refreshInteractiveRect()
        }
    }

    init(screen: NSScreen, engine: NotchEngine, config: Config, settings: SettingsStore,
         content: @escaping (NotchViewModel) -> AnyView) {
        screenFrame = screen.frame
        self.config = config
        let pill = NotchLayout.adjustedPill(widthOffset: config.pillWidthOffset, heightOffset: config.pillHeightOffset)
        let notch = NotchLayout.notchRect(screenFrame: screen.frame,
                                          leftArea: config.forceSimulatedNotch ? nil : screen.auxiliaryTopLeftArea,
                                          rightArea: config.forceSimulatedNotch ? nil : screen.auxiliaryTopRightArea,
                                          topInset: screen.safeAreaInsets.top, pill: pill)
        viewModel = NotchViewModel(presentation: engine.presentation, notchSize: notch.size)
        panel = NotchPanel(screen: screen, hideFromCapture: config.hideFromCapture)
        hostingView = NotchHostingView(rootView: NotchRootView(viewModel: viewModel, settings: settings, content: content))
        hostingView.sizingOptions = []
        hostingView.frame = NSRect(origin: .zero, size: NotchLayout.panelSize)
        panel.contentView = hostingView
        refreshInteractiveRect()

        let interaction = NotchInteraction(view: hostingView, engine: engine) { [weak hostingView] in
            hostingView?.interactiveRect ?? .zero
        }
        hostingView.onMouseDown = { [weak interaction] event in interaction?.mouseDown(at: event) }
        self.interaction = interaction
        panel.orderFrontRegardless()
        interaction.refreshHover()
    }

    /// The panel's current contents as a bitmap (at the screen's backing scale), drawn by AppKit
    /// itself, so it needs no screen-recording permission. Used by the screenshot mode.
    func snapshot() -> NSBitmapImageRep? {
        hostingView.layoutSubtreeIfNeeded()
        guard let rep = hostingView.bitmapImageRepForCachingDisplay(in: hostingView.bounds) else { return nil }
        hostingView.cacheDisplay(in: hostingView.bounds, to: rep)
        return rep
    }

    func update(_ presentation: NotchPresentation) {
        viewModel.presentation = presentation
        refreshInteractiveRect()
    }

    /// A hidden notch takes no pointer input unless it shows a notification.
    private func refreshInteractiveRect() {
        hostingView.interactiveRect = viewModel.isVisible ? hostingView.shapeRect(for: viewModel.shapeSize) : .zero
        interaction?.refreshHover()
    }

    func close() {
        interaction?.invalidate()
        interaction = nil
        panel.orderOut(nil)
        panel.close()
    }
}
