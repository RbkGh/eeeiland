import AppKit
import SwiftUI
import CoreGraphics
import os
import EeeilandCore

/// Keeps one `NotchController` per selected display, mirrors the shared engine to all of them and
/// applies the hide rules (fullscreen, games) per display.
@MainActor
final class NotchCoordinator {
    private let engine: NotchEngine
    private let settings: SettingsStore
    private weak var services: AppServices?
    private let content: (NotchViewModel) -> AnyView
    private var controllers: [UInt32: NotchController] = [:]
    private var screenObserver: NSObjectProtocol?
    private let screenWatcher = ScreenWatcher()
    private var settingsObservations: [SettingsObservation] = []
    /// Last value written to `engine.isSuspended`, so it is only touched on our own changes.
    private var suspendedByHiding = false
    private let log = Logger(subsystem: "com.eeeiland.app", category: "NotchCoordinator")

    /// A snapshot of the notch on the lowest-numbered display (see `NotchController.snapshot`).
    func snapshot() -> NSBitmapImageRep? {
        controllers.sorted { $0.key < $1.key }.first?.value.snapshot()
    }

    init(engine: NotchEngine, settings: SettingsStore, services: AppServices? = nil,
         content: @escaping (NotchViewModel) -> AnyView) {
        self.engine = engine
        self.settings = settings
        self.services = services
        self.content = content
        engine.onChange = { [weak self] presentation in
            self?.controllers.values.forEach { $0.update(presentation) }
        }
        services?.haptics.attach(to: engine)
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.rebuild()
                self?.screenWatcher.check()
            }
        }
        screenWatcher.onChange = { [weak self] _ in self?.applyHiding() }
        settingsObservations = [
            SettingsObservation(settings, { NotchController.Config($0) }) { [weak self] _ in self?.rebuild() },
            SettingsObservation(settings, { [$0.hideInFullscreen, $0.hideWhileGaming] }) { [weak self] _ in
                self?.updateWatcher()
            },
        ]
        updateWatcher()
    }

    deinit {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }

    func rebuild() {
        var screensByID: [UInt32: NSScreen] = [:]
        var infos: [ScreenInfo] = []
        let main = NSScreen.main
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                continue
            }
            let id = number.uint32Value
            screensByID[id] = screen
            infos.append(ScreenInfo(id: id, isBuiltIn: CGDisplayIsBuiltin(id) != 0, isMain: screen == main))
        }
        let selected = Set(DisplaySelector.select(settings.settings.displayChoice, from: infos))
        let config = NotchController.Config(settings.settings)

        for (id, controller) in controllers {
            let screen = screensByID[id]
            let stale = !selected.contains(id) || screen?.frame != controller.screenFrame || controller.config != config
            if stale {
                services?.lock.unregisterNotchWindow(controller.panel)
                controller.close()
                controllers[id] = nil
            }
        }
        for id in selected where controllers[id] == nil {
            guard let screen = screensByID[id] else { continue }
            let controller = NotchController(screen: screen, engine: engine, config: config, settings: settings,
                                             content: content)
            services?.lock.registerNotchWindow(controller.panel)
            controllers[id] = controller
        }
        applyHiding()
        log.info("Notch displays: \(self.controllers.keys.sorted(), privacy: .public)")
    }

    private func updateWatcher() {
        let s = settings.settings
        screenWatcher.isEnabled = s.hideInFullscreen || s.hideWhileGaming
        applyHiding()
    }

    /// Hides idle/live content per display, and suspends expansion while every notch is hidden.
    private func applyHiding() {
        let state = screenWatcher.state
        let s = settings.settings
        for (id, controller) in controllers {
            controller.isHidden = HideRules.isHidden(settings: s,
                                                     frontmostFullscreenOnScreen: state.fullscreenDisplays.contains(id),
                                                     frontmostIsGame: state.frontmostIsGame)
        }
        let suspend = !controllers.isEmpty && controllers.values.allSatisfy(\.isHidden)
        if suspend != suspendedByHiding {
            suspendedByHiding = suspend
            engine.isSuspended = suspend
        }
    }
}
