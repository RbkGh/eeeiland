import AppKit
import SwiftUI
import EeeilandCore

/// Owns the long-lived objects of the agent. Later tasks add their managers here.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var settings: SettingsStore?
    private var engine: NotchEngine?
    private var coordinator: NotchCoordinator?
    private var statusMenu: StatusMenu?

    /// Constructed from top-level `main.swift`; all real setup happens on the main actor in
    /// `applicationDidFinishLaunching`.
    nonisolated override init() {
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settings = SettingsStore()
        let engine = NotchEngine(scheduler: MainQueueScheduler(), hoverDelay: settings.settings.hoverDelay)
        let coordinator = NotchCoordinator(engine: engine, settings: settings) { viewModel in
            AnyView(NotchContentView(viewModel: viewModel))
        }
        coordinator.rebuild()

        self.settings = settings
        self.engine = engine
        self.coordinator = coordinator
        self.statusMenu = StatusMenu()
    }
}
