import AppKit

/// Status bar item and its menu. Later tasks append debug actions via `addDebugItem`.
@MainActor
final class StatusMenu {
    private let item: NSStatusItem
    private let menu = NSMenu()
    private let debugMenu = NSMenu(title: "Debug")
    private let debugParent = NSMenuItem(title: "Debug", action: nil, keyEquivalent: "")
    private(set) var debugItems: [NSMenuItem] = []

    init(openSettings: @escaping () -> Void, openDiagnostics: @escaping () -> Void) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Eeeiland")

        menu.addItem(ClosureMenuItem(title: "Settings…", handler: openSettings))
        menu.addItem(ClosureMenuItem(title: "Diagnostics…", handler: openDiagnostics))
        debugParent.submenu = debugMenu
        debugParent.isHidden = true
        menu.addItem(debugParent)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Eeeiland", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
        item.menu = menu
    }

    func addDebugItem(_ title: String, action: @escaping () -> Void) {
        let entry = ClosureMenuItem(title: title, handler: action)
        debugItems.append(entry)
        debugMenu.addItem(entry)
        debugParent.isHidden = false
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
