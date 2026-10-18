import AppKit
import SwiftUI
import CoreGraphics
import os
import EeeilandCore

/// Keeps one `NotchController` per selected display and mirrors the shared engine to all of them.
@MainActor
final class NotchCoordinator {
    private let engine: NotchEngine
    private let settings: SettingsStore
    private let content: (NotchViewModel) -> AnyView
    private var controllers: [UInt32: NotchController] = [:]
    private var screenObserver: NSObjectProtocol?
    private let log = Logger(subsystem: "com.eeeiland.app", category: "NotchCoordinator")

    init(engine: NotchEngine, settings: SettingsStore, content: @escaping (NotchViewModel) -> AnyView) {
        self.engine = engine
        self.settings = settings
        self.content = content
        engine.onChange = { [weak self] presentation in
            self?.controllers.values.forEach { $0.update(presentation) }
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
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
        let hide = settings.settings.hideFromScreenCapture

        for (id, controller) in controllers {
            let screen = screensByID[id]
            let stale = !selected.contains(id) || screen?.frame != controller.screenFrame
                || controller.hideFromCapture != hide
            if stale {
                controller.close()
                controllers[id] = nil
            }
        }
        for id in selected where controllers[id] == nil {
            guard let screen = screensByID[id] else { continue }
            controllers[id] = NotchController(screen: screen, engine: engine, hideFromCapture: hide, content: content)
        }
        log.info("Notch displays: \(self.controllers.keys.sorted(), privacy: .public)")
    }
}
