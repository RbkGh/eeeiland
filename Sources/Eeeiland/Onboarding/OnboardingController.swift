import AppKit
import SwiftUI
import Observation
import os
import EeeilandCore
import EeeilandSystem

enum OnboardingPage: Int, CaseIterable {
    case welcome, accessibility, media, bluetooth, calendar, location, done
}

/// State of the welcome tour: the current page and live permission statuses (polled every second while shown).
@MainActor
@Observable
final class OnboardingModel {
    var page: OnboardingPage = .welcome
    /// +1 when moving forward, -1 backward; drives the page transition direction.
    private(set) var direction = 1
    private(set) var accessibility = AccessibilityPermission.isTrusted
    private(set) var bluetooth = BluetoothAuthorization.current()
    /// Automation per `AutomationProbe.targets` bundle ID; missing until the first probe finishes.
    private(set) var automation: [String: AutomationPermission] = [:]
    private(set) var isRequestingAutomation = false

    @ObservationIgnored let services: AppServices
    @ObservationIgnored var onFinish: (() -> Void)?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var isProbing = false
    @ObservationIgnored private let queue = DispatchQueue(label: "com.eeeiland.app.onboarding-automation",
                                                          qos: .userInitiated)

    init(services: AppServices) {
        self.services = services
    }

    var calendar: PermissionState { services.calendar.authorization }
    var location: PermissionState { services.weather.locationAuthorization }

    // MARK: Navigation

    func next() {
        guard let following = OnboardingPage(rawValue: page.rawValue + 1) else { finish(); return }
        direction = 1
        page = following
        poll()
    }

    func back() {
        guard let previous = OnboardingPage(rawValue: page.rawValue - 1) else { return }
        direction = -1
        page = previous
    }

    func finish() { onFinish?() }

    func reset() {
        direction = 1
        page = .welcome
    }

    // MARK: Polling

    func startPolling() {
        poll()
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stopPolling() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        let trusted = AccessibilityPermission.isTrusted
        if trusted != accessibility { accessibility = trusted }
        let bt = BluetoothAuthorization.current()
        if bt != bluetooth { bluetooth = bt }
        if page == .media { probeAutomation() }
    }

    /// Never prompts; off the main thread because Apple Events can block.
    private func probeAutomation() {
        guard !isProbing, !isRequestingAutomation else { return }
        isProbing = true
        queue.async { [weak self] in
            var results: [String: AutomationPermission] = [:]
            for target in AutomationProbe.targets {
                results[target.bundleID] = AutomationProbe.permission(bundleID: target.bundleID)
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isProbing = false
                    if self.automation != results { self.automation = results }
                }
            }
        }
    }

    // MARK: Requests

    func requestAccessibility() {
        AccessibilityPermission.prompt()
        openSystemSettings(.accessibility)
    }

    /// Asks each running target app in turn (each may show a consent prompt); apps that aren't running are
    /// reported as such and can be asked again after opening them.
    func requestAutomation() {
        guard !isRequestingAutomation else { return }
        isRequestingAutomation = true
        let targets = AutomationProbe.targets.map(\.bundleID)
        queue.async { [weak self] in
            var results: [String: AutomationPermission] = [:]
            for id in targets {
                results[id] = AutomationProbe.isRunning(bundleID: id)
                    ? AutomationProbe.request(bundleID: id) : .appNotRunning
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isRequestingAutomation = false
                    self.automation = results
                }
            }
        }
    }

    func requestBluetooth() {
        if bluetooth == .notDetermined {
            BluetoothPermission.shared.request()
        } else {
            openSystemSettings(.bluetooth)
        }
    }

    func requestCalendar() {
        if calendar == .notDetermined { services.calendar.requestAccess() } else { openSystemSettings(.calendars) }
    }

    func requestLocation() {
        if location == .notDetermined { services.weather.requestLocationAccess() } else { openSystemSettings(.location) }
    }
}

/// Shows the welcome tour on first launch (`!hasCompletedOnboarding`) and on request. Finishing or closing the
/// window marks onboarding as completed.
@MainActor
final class OnboardingController: NSObject, NSWindowDelegate {
    private let services: AppServices
    private let model: OnboardingModel
    private var window: NSWindow?
    private let log = Logger(subsystem: "com.eeeiland.app", category: "Onboarding")

    init(services: AppServices) {
        self.services = services
        self.model = OnboardingModel(services: services)
        super.init()
        model.onFinish = { [weak self] in self?.window?.close() }
    }

    func showIfNeeded() {
        guard !services.settings.settings.hasCompletedOnboarding else { return }
        show()
    }

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        if !window.isVisible {
            model.reset()
            window.center()
            log.info("Showing onboarding")
        }
        model.startPolling()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 460),
                              styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.contentViewController = NSHostingController(rootView: OnboardingView(model: model))
        window.setContentSize(NSSize(width: 640, height: 460))
        window.title = "Welcome to Eeeiland"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.delegate = self
        return window
    }

    func windowWillClose(_ notification: Notification) {
        model.stopPolling()
        if !services.settings.settings.hasCompletedOnboarding {
            services.settings.settings.hasCompletedOnboarding = true
        }
        log.info("Onboarding closed on page \(self.model.page.rawValue)")
    }
}
