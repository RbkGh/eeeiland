import Foundation
import os
import EeeilandCore

/// Performs `eeeiland://` URLs (see `DeepLink`).
@MainActor
final class DeepLinkRouter {
    private let services: AppServices
    private let openSettings: (SettingsTab?) -> Void
    private let openDiagnostics: () -> Void
    private let openOnboarding: () -> Void
    private let log = Logger(subsystem: "com.eeeiland.app", category: "DeepLink")

    init(services: AppServices, openSettings: @escaping (SettingsTab?) -> Void,
         openDiagnostics: @escaping () -> Void, openOnboarding: @escaping () -> Void) {
        self.services = services
        self.openSettings = openSettings
        self.openDiagnostics = openDiagnostics
        self.openOnboarding = openOnboarding
    }

    /// Returns false (and logs) for URLs that aren't valid deep links.
    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard let link = DeepLink.parse(url) else {
            log.error("Ignoring unknown URL \(url.absoluteString, privacy: .public)")
            return false
        }
        log.info("Deep link \(url.absoluteString, privacy: .public)")
        switch link {
        case .settings(let tab):
            openSettings(tab)
        case .diagnostics:
            openDiagnostics()
        case .onboarding:
            openOnboarding()
        case .keepAwake(let action):
            switch action {
            case .on: services.keepAwake.set(true)
            case .off: services.keepAwake.set(false)
            case .toggle: services.keepAwake.toggle()
            }
        case .focus(let on, let name):
            services.focus.setFromDeepLink(on: on, name: name)
        case .expand(let view):
            services.engine.expand(to: view)
        }
        return true
    }
}
