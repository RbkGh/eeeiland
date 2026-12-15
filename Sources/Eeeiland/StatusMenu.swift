import AppKit
import Observation

/// Status bar item and its menu. Later tasks append debug actions via `addDebugItem`.
/// Follows `hideMenuBarIcon` live; with the icon hidden, relaunching the app opens Settings
/// (`AppWindows.handleReopen`).
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item: NSStatusItem
    private let menu = NSMenu()
    /// Nil only through the pre-integration shim `init(openSettings:openDiagnostics:)`.
    private weak var services: AppServices?
    private let keepAwakeItem: ClosureMenuItem
    private let debugMenu = NSMenu(title: "Debug")
    private let debugParent = NSMenuItem(title: "Debug", action: nil, keyEquivalent: "")
    private(set) var debugItems: [NSMenuItem] = []

    convenience init(services: AppServices, openSettings: @escaping () -> Void,
                     openDiagnostics: @escaping () -> Void) {
        self.init(optionalServices: services, openSettings: openSettings, openDiagnostics: openDiagnostics)
    }

    @available(*, deprecated, message: "Integration shim: use init(services:openSettings:openDiagnostics:)")
    convenience init(openSettings: @escaping () -> Void, openDiagnostics: @escaping () -> Void) {
        self.init(optionalServices: nil, openSettings: openSettings, openDiagnostics: openDiagnostics)
    }

    private init(optionalServices services: AppServices?, openSettings: @escaping () -> Void,
                 openDiagnostics: @escaping () -> Void) {
        self.services = services
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        keepAwakeItem = ClosureMenuItem(title: "Keep Awake") { [weak keepAwake = services?.keepAwake] in
            keepAwake?.toggle()
        }
        super.init()
        item.button?.image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Eeeiland")

        let settings = ClosureMenuItem(title: "Settings…", handler: openSettings)
        settings.keyEquivalent = ","
        menu.addItem(settings)
        menu.addItem(ClosureMenuItem(title: "Diagnostics…", handler: openDiagnostics))
        if services != nil {
            menu.addItem(.separator())
            menu.addItem(keepAwakeItem)
            menu.addItem(ClosureMenuItem(title: "Restore Dismissed Activities") { [weak engine = services?.engine] in
                engine?.restoreDismissed()
            })
        }
        debugParent.submenu = debugMenu
        debugParent.isHidden = true
        menu.addItem(.separator())
        menu.addItem(debugParent)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Eeeiland", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
        menu.delegate = self
        item.menu = menu

        followIconVisibility()
    }

    func addDebugItem(_ title: String, action: @escaping () -> Void) {
        let entry = ClosureMenuItem(title: title, handler: action)
        debugItems.append(entry)
        debugMenu.addItem(entry)
        debugParent.isHidden = false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        keepAwakeItem.state = services?.keepAwake.isOn == true ? .on : .off
    }

    /// Applies `hideMenuBarIcon` now and again on every change.
    private func followIconVisibility() {
        guard let services else { return }
        let hidden = withObservationTracking {
            services.settings.settings.hideMenuBarIcon
        } onChange: { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.followIconVisibility() }
            }
        }
        if item.isVisible == hidden { item.isVisible = !hidden }
    }
}

private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func fire() { handler() }
}
