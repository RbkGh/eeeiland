import AppKit
import SwiftUI
import EeeilandCore

/// Owns the app's ordinary windows: Settings, Diagnostics and the onboarding tour.
@MainActor
final class AppWindows {
    private let services: AppServices
    private let navigation = SettingsNavigation()
    private let presenter = WindowPresenter()
    private var settingsWindow: NSWindow?
    private var diagnostics: DiagnosticsModel?
    private(set) lazy var onboarding = OnboardingController(services: services)

    init(services: AppServices) {
        self.services = services
    }

    /// Shows Settings, optionally on a specific tab.
    func showSettings(tab: SettingsTab? = nil) {
        if let tab { navigation.tab = tab }
        let window = settingsWindow ?? makeSettingsWindow()
        settingsWindow = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func showDiagnostics() {
        let model = diagnostics ?? DiagnosticsModel(services: services)
        diagnostics = model
        presenter.show(title: "Eeeiland Diagnostics", content: DiagnosticsView(model: model),
                       onShow: { model.start() }, onClose: { model.stop() })
    }

    func showOnboarding() { onboarding.show() }

    /// Call once at launch: shows the tour when it was never completed.
    func showOnboardingIfNeeded() { onboarding.showIfNeeded() }

    /// From `applicationShouldHandleReopen`: launching the app again while it runs (the only way back in
    /// when the menu bar icon is hidden) opens Settings, or the tour if it is still pending.
    func handleReopen() {
        if services.settings.settings.hasCompletedOnboarding {
            showSettings()
        } else {
            showOnboarding()
        }
    }

    private func makeSettingsWindow() -> NSWindow {
        let actions = SettingsActions(
            openDiagnostics: { [weak self] in self?.showDiagnostics() },
            showOnboarding: { [weak self] in
                self?.services.settings.settings.hasCompletedOnboarding = false
                self?.showOnboarding()
            })
        let root = SettingsWindowView(services: services, navigation: navigation, actions: actions)
        let hosting = NSHostingController(rootView: root)
        hosting.sceneBridgingOptions = [.title, .toolbars]
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 520),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.contentViewController = hosting
        window.setContentSize(NSSize(width: 720, height: 520))
        window.contentMinSize = NSSize(width: 720, height: 520)
        window.title = "Eeeiland Settings"
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("EeeilandSettings")
        if !window.setFrameUsingName("EeeilandSettings") { window.center() }
        return window
    }
}
