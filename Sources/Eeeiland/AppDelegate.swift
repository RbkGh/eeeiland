import AppKit
import SwiftUI
import ServiceManagement
import os
import EeeilandCore
import EeeilandSystem

/// Owns the long-lived objects of the agent.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var services: AppServices?
    private var coordinator: NotchCoordinator?
    private var statusMenu: StatusMenu?
    private var presenter: NowPlayingPresenter?
    private var windows: AppWindows?
    private var deepLinks: DeepLinkRouter?
    private var screenshots: ScreenshotMode?
    private var isReconcilingLaunchAtLogin = false
    private let log = Logger(subsystem: "com.eeeiland.app", category: "AppDelegate")

    /// Constructed from top-level `main.swift`; all real setup happens on the main actor in
    /// `applicationDidFinishLaunching`.
    nonisolated override init() {
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settings = SettingsStore()
        // Screenshot mode only ever shows demo data: no real track, events, weather or devices.
        let demo = ScreenshotMode.outputDirectory != nil
        let engine = NotchEngine(scheduler: MainQueueScheduler(), hoverDelay: settings.settings.hoverDelay)
        let sounds = SoundPlayer(settings: settings)
        let haptics = Haptics(settings: settings)
        let presenter = NowPlayingPresenter(engine: engine, scheduler: MainQueueScheduler())
        let media = MediaManager(engine: engine, presenter: presenter, appleScript: AppleScriptMedia(),
                                 settings: settings)
        let waveform = WaveformManager(engine: engine, tap: AudioTap(), settings: settings)
        media.onTrackChange = { [weak waveform] track in waveform?.trackChanged(track) }
        let hud = HUDManager(engine: engine, tap: MediaKeyTap(), audio: AudioOutput(),
                             brightness: DisplayBrightness(), settings: settings)
        let battery = BatteryManager(engine: engine, power: PowerSource(), settings: settings, sounds: sounds)
        let devices = DeviceManager(engine: engine, monitor: BluetoothMonitor(), settings: settings, sounds: sounds)
        let services = AppServices(
            settings: settings, engine: engine, sounds: sounds, haptics: haptics,
            keepAwake: KeepAwakeManager(engine: engine, settings: settings),
            media: media, waveform: waveform, hud: hud, battery: battery, devices: devices,
            calendar: CalendarManager(engine: engine, settings: settings, sounds: sounds),
            weather: WeatherManager(settings: settings),
            focus: FocusManager(engine: engine, settings: settings, sounds: sounds),
            lock: LockManager(engine: engine, settings: settings, sounds: sounds))
        services.lock.services = services
        self.services = services
        self.presenter = presenter
        applyEngineSettings(settings.settings)

        let coordinator = NotchCoordinator(engine: engine, settings: settings, services: services) { viewModel in
            AnyView(NotchContentView(viewModel: viewModel, services: services))
        }
        coordinator.rebuild()
        self.coordinator = coordinator

        let windows = AppWindows(services: services)
        self.windows = windows
        deepLinks = DeepLinkRouter(
            services: services,
            openSettings: { [weak windows] tab in windows?.showSettings(tab: tab) },
            openDiagnostics: { [weak windows] in windows?.showDiagnostics() },
            openOnboarding: { [weak windows] in windows?.showOnboarding() })
        let statusMenu = StatusMenu(
            services: services,
            openSettings: { [weak windows] in windows?.showSettings() },
            openDiagnostics: { [weak windows] in windows?.showDiagnostics() })
        self.statusMenu = statusMenu

        hud.start()
        statusMenu.addDebugItem("Fake volume") { [weak hud] in hud?.showFakeVolume() }
        statusMenu.addDebugItem("Fake brightness") { [weak hud] in hud?.showFakeBrightness() }

        if settings.settings.enableNowPlaying && !demo { media.start() }
        statusMenu.addDebugItem("Fake track") { [weak media] in
            media?.injectFake(Track(title: "Fake Track With A Fairly Long Title", artist: "Eeeiland",
                                    album: "Debug", duration: 180, elapsed: 0, timestamp: Date(), rate: 1,
                                    isPlaying: true))
        }

        battery.start()
        statusMenu.addDebugItem("Fake charging") { [weak battery] in battery?.fakeCharging() }
        statusMenu.addDebugItem("Fake low battery") { [weak battery] in battery?.fakeLowBattery() }

        if !demo { devices.start() }
        statusMenu.addDebugItem("Fake AirPods connected") { [weak devices] in devices?.fakeConnect() }
        statusMenu.addDebugItem("Fake AirPods disconnected") { [weak devices] in devices?.fakeDisconnect() }
        statusMenu.addDebugItem("Fake AirPods low battery") { [weak devices] in devices?.fakeLowBattery() }

        if !demo {
            services.calendar.start()
            services.weather.start()
            services.focus.start()
            services.lock.start()
        }
        services.keepAwake.start()
        statusMenu.addDebugItem("Fake upcoming event") { [weak services] in services?.calendar.fakeUpcomingEvent() }
        statusMenu.addDebugItem("Fake time to leave") { [weak services] in services?.calendar.fakeTimeToLeave() }
        statusMenu.addDebugItem("Fake Focus") { [weak services] in services?.focus.fakeFocus() }
        statusMenu.addDebugItem("Fake lock") { [weak services] in services?.lock.fakeLock() }

        let actual = SMAppService.mainApp.status == .enabled
        if settings.settings.launchAtLogin != actual { settings.settings.launchAtLogin = actual }
        settings.onChange = { [weak self] old, new in self?.settingsChanged(from: old, to: new) }
        if let dir = ScreenshotMode.outputDirectory {
            let shots = ScreenshotMode(services: services, coordinator: coordinator, directory: dir)
            screenshots = shots
            shots.run()
        } else {
            windows.showOnboardingIfNeeded()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        windows?.handleReopen()   // Settings, or the tour if it is still pending
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { deepLinks?.handle(url) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        services?.focus.stop()
        services?.lock.stop()
        services?.calendar.stop()
        services?.weather.stop()
    }

    private func applyEngineSettings(_ s: EeeilandCore.Settings) {
        guard let engine = services?.engine else { return }
        engine.hoverDelay = s.hoverDelay
        engine.expandOnHover = s.expandOnHover
        engine.expandIdle = s.expandIdle
        engine.idleActivity = s.idleActivity
        engine.swipeToSkip = s.swipeToSkip
        engine.swipeToDismiss = s.swipeToDismiss
    }

    private func settingsChanged(from old: EeeilandCore.Settings, to new: EeeilandCore.Settings) {
        guard let services else { return }
        applyEngineSettings(new)
        if new.displayChoice != old.displayChoice || new.hideFromScreenCapture != old.hideFromScreenCapture {
            coordinator?.rebuild()
        }
        if new.enableNowPlaying != old.enableNowPlaying {
            if new.enableNowPlaying {
                services.media.start()
            } else {
                presenter?.update(nil)
                services.media.stop()
            }
        }
        if new.enableDeviceNotifications != old.enableDeviceNotifications { services.devices.settingsChanged() }
        if new.enableLiveWaveform != old.enableLiveWaveform { services.waveform.settingsChanged() }
        services.calendar.settingsChanged()
        services.weather.settingsChanged()
        services.focus.settingsChanged()
        services.lock.settingsChanged()
        if new.keepAwake != services.keepAwake.isOn { services.keepAwake.set(new.keepAwake) }
        if new.launchAtLogin != old.launchAtLogin, !isReconcilingLaunchAtLogin { applyLaunchAtLogin(new.launchAtLogin) }
    }

    private func applyLaunchAtLogin(_ wanted: Bool) {
        let service = SMAppService.mainApp
        do {
            if wanted { try service.register() } else { try service.unregister() }
        } catch {
            log.error("Launch at login change failed: \(error.localizedDescription, privacy: .public)")
        }
        let actual = service.status == .enabled
        if let settings = services?.settings, settings.settings.launchAtLogin != actual {
            isReconcilingLaunchAtLogin = true
            settings.settings.launchAtLogin = actual
            isReconcilingLaunchAtLogin = false
        }
    }
}
