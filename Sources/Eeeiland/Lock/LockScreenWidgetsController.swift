import AppKit
import SwiftUI
import Observation
import EeeilandCore
import EeeilandSystem

/// Battery and connected devices for the widgets, polled while the widgets are visible (the other cards read
/// their managers' observable state directly).
@MainActor
@Observable
final class LockWidgetsModel {
    private(set) var battery: BatteryState?
    private(set) var devices: [BluetoothDevice] = []
    @ObservationIgnored private let power = PowerSource()
    @ObservationIgnored private let bluetooth = BluetoothMonitor()
    @ObservationIgnored private var timer: Timer?

    static let refreshInterval: TimeInterval = 30

    func startRefreshing() {
        refresh()
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func stopRefreshing() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        let b = power.current()
        battery = b.hasBattery ? b : nil
        // Audio devices first, then anything else that reports a battery (keyboards, mice).
        let all = bluetooth.connectedDevices()
        devices = all.filter(\.kind.isAudio) + all.filter { !$0.kind.isAudio && $0.battery != nil }
    }
}

/// Borderless transparent panel with the lock-screen cards, centered below the lock-screen clock on the
/// built-in display (or the main display when there is none).
@MainActor
final class LockScreenWidgetsController {
    private weak var manager: LockManager?
    private var panel: NSPanel?
    private let model = LockWidgetsModel()
    /// The space the panel was added to, so `hide()` can take it out again.
    private weak var space: LockSpace?

    static let panelHeight: CGFloat = 132
    static let maxPanelWidth: CGFloat = 980

    init(manager: LockManager) { self.manager = manager }

    /// Shows the widgets. With a space they go into it (real lock screen); without one the panel is an
    /// ordinary topmost window (fake lock preview).
    func show(inLockSpace lockSpace: LockSpace?) {
        guard let services = manager?.services, let screen = Self.targetScreen() else { return }
        let panel = self.panel ?? makePanel(services: services)
        self.panel = panel
        panel.setFrame(Self.frame(on: screen), display: true)
        model.startRefreshing()
        panel.orderFrontRegardless()
        if let lockSpace, space !== lockSpace {
            lockSpace.add(windowNumber: panel.windowNumber)
            space = lockSpace
        }
    }

    func hide() {
        model.stopRefreshing()
        guard let panel else { return }
        if let space {
            space.remove(windowNumber: panel.windowNumber)
            self.space = nil
        }
        panel.orderOut(nil)
    }

    func close() {
        hide()
        panel?.close()
        panel = nil
    }

    private func makePanel(services: AppServices) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        let root = LockScreenWidgetsView(services: services, model: model)
            .environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        panel.contentView = host
        return panel
    }

    private static func frame(on screen: NSScreen) -> NSRect {
        let f = screen.frame
        let width = min(f.width - 80, maxPanelWidth)
        // The lock-screen clock occupies roughly the top fifth; the cards sit just below it.
        let top = f.maxY - f.height * 0.27
        return NSRect(x: f.midX - width / 2, y: top - panelHeight, width: width, height: panelHeight)
    }

    private static func targetScreen() -> NSScreen? {
        let builtIn = NSScreen.screens.first { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            else { return false }
            return CGDisplayIsBuiltin(id.uint32Value) != 0
        }
        return builtIn ?? NSScreen.main ?? NSScreen.screens.first
    }
}
