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
    private var diagnostics: DiagnosticsModel?
    private var isReconcilingLaunchAtLogin = false
    private let windows = WindowPresenter()
    private let log = Logger(subsystem: "com.eeeiland.app", category: "AppDelegate")

    /// Constructed from top-level `main.swift`; all real setup happens on the main actor in
    /// `applicationDidFinishLaunching`.
    nonisolated override init() {
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settings = SettingsStore()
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
        let battery = BatteryManager(engine: engine, power: PowerSource(), settings: settings)
        let devices = DeviceManager(engine: engine, monitor: BluetoothMonitor(), settings: settings)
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

        let coordinator = NotchCoordinator(engine: engine, settings: settings) { viewModel in
            AnyView(NotchContentView(viewModel: viewModel, services: services))
        }
        coordinator.rebuild()
        self.coordinator = coordinator

        let statusMenu = StatusMenu(
            openSettings: { [weak self] in self?.showSettings() },
            openDiagnostics: { [weak self] in self?.showDiagnostics() })
        self.statusMenu = statusMenu

        hud.start()
        statusMenu.addDebugItem("Fake volume") { [weak hud] in hud?.showFakeVolume() }
        statusMenu.addDebugItem("Fake brightness") { [weak hud] in hud?.showFakeBrightness() }

        if settings.settings.enableNowPlaying { media.start() }
        statusMenu.addDebugItem("Fake track") { [weak media] in
            media?.injectFake(Track(title: "Fake Track With A Fairly Long Title", artist: "Eeeiland",
                                    album: "Debug", duration: 180, elapsed: 0, timestamp: Date(), rate: 1,
                                    isPlaying: true))
        }

        battery.start()
        statusMenu.addDebugItem("Fake charging") { [weak battery] in battery?.fakeCharging() }
        statusMenu.addDebugItem("Fake low battery") { [weak battery] in battery?.fakeLowBattery() }

        devices.start()
        statusMenu.addDebugItem("Fake AirPods connected") { [weak devices] in devices?.fakeConnect() }
        statusMenu.addDebugItem("Fake AirPods disconnected") { [weak devices] in devices?.fakeDisconnect() }

        services.calendar.start()
        services.weather.start()
        services.focus.start()
        services.lock.start()
        services.keepAwake.start()
        statusMenu.addDebugItem("Fake upcoming event") { [weak services] in services?.calendar.fakeUpcomingEvent() }
        statusMenu.addDebugItem("Fake time to leave") { [weak services] in services?.calendar.fakeTimeToLeave() }
        statusMenu.addDebugItem("Fake Focus") { [weak services] in services?.focus.fakeFocus() }
        statusMenu.addDebugItem("Fake lock") { [weak services] in services?.lock.fakeLock() }

        let actual = SMAppService.mainApp.status == .enabled
        if settings.settings.launchAtLogin != actual { settings.settings.launchAtLogin = actual }
        settings.onChange = { [weak self] old, new in self?.settingsChanged(from: old, to: new) }
    }

    private func showSettings() {
        guard let services else { return }
        windows.show(title: "Eeeiland Settings", content: SettingsView(store: services.settings))
    }

    private func showDiagnostics() {
        guard let services else { return }
        let model = diagnostics ?? DiagnosticsModel(hud: services.hud, media: services.media,
                                                    waveform: services.waveform)
        diagnostics = model
        windows.show(title: "Eeeiland Diagnostics", content: DiagnosticsView(model: model),
                     onShow: { model.start() }, onClose: { model.stop() })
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
