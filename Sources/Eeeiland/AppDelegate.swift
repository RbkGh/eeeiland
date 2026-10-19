import AppKit
import SwiftUI
import ServiceManagement
import os
import EeeilandCore
import EeeilandSystem

/// Owns the long-lived objects of the agent. Later tasks add their managers here.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var settings: SettingsStore?
    private var engine: NotchEngine?
    private var coordinator: NotchCoordinator?
    private var statusMenu: StatusMenu?
    private var hud: HUDManager?
    private var media: MediaManager?
    private var battery: BatteryManager?
    private var devices: DeviceManager?
    private var waveform: WaveformManager?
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
        let presenter = NowPlayingPresenter(engine: engine, scheduler: MainQueueScheduler())
        let media = MediaManager(engine: engine, presenter: presenter, appleScript: AppleScriptMedia(),
                                 settings: settings)
        let waveform = WaveformManager(engine: engine, tap: AudioTap(), settings: settings)
        media.onTrackChange = { [weak waveform] track in waveform?.trackChanged(track) }
        self.waveform = waveform
        let coordinator = NotchCoordinator(engine: engine, settings: settings) { viewModel in
            AnyView(NotchContentView(viewModel: viewModel, media: media, waveform: waveform))
        }
        coordinator.rebuild()

        self.settings = settings
        self.engine = engine
        self.presenter = presenter
        self.coordinator = coordinator
        let statusMenu = StatusMenu(
            openSettings: { [weak self] in
                guard let self, let settings = self.settings else { return }
                self.windows.show(title: "Eeeiland Settings", content: SettingsView(store: settings))
            },
            openDiagnostics: { [weak self] in
                guard let self, let hud = self.hud, let media = self.media,
                      let waveform = self.waveform else { return }
                let model = self.diagnostics ?? DiagnosticsModel(hud: hud, media: media, waveform: waveform)
                self.diagnostics = model
                self.windows.show(title: "Eeeiland Diagnostics", content: DiagnosticsView(model: model),
                                  onShow: { model.start() }, onClose: { model.stop() })
            })
        self.statusMenu = statusMenu

        let hud = HUDManager(engine: engine, tap: MediaKeyTap(), audio: AudioOutput(),
                             brightness: DisplayBrightness(), settings: settings)
        hud.start()
        self.hud = hud
        statusMenu.addDebugItem("Fake volume") { [weak hud] in hud?.showFakeVolume() }
        statusMenu.addDebugItem("Fake brightness") { [weak hud] in hud?.showFakeBrightness() }

        if settings.settings.enableNowPlaying { media.start() }
        self.media = media
        statusMenu.addDebugItem("Fake track") { [weak media] in
            media?.injectFake(Track(title: "Fake Track With A Fairly Long Title", artist: "Eeeiland",
                                    album: "Debug", duration: 180, elapsed: 0, timestamp: Date(), rate: 1,
                                    isPlaying: true))
        }

        let battery = BatteryManager(engine: engine, power: PowerSource(), settings: settings)
        battery.start()
        self.battery = battery
        statusMenu.addDebugItem("Fake charging") { [weak battery] in battery?.fakeCharging() }
        statusMenu.addDebugItem("Fake low battery") { [weak battery] in battery?.fakeLowBattery() }

        let devices = DeviceManager(engine: engine, monitor: BluetoothMonitor(), settings: settings)
        devices.start()
        self.devices = devices
        statusMenu.addDebugItem("Fake AirPods connected") { [weak devices] in devices?.fakeConnect() }
        statusMenu.addDebugItem("Fake AirPods disconnected") { [weak devices] in devices?.fakeDisconnect() }

        let actual = SMAppService.mainApp.status == .enabled
        if settings.settings.launchAtLogin != actual { settings.settings.launchAtLogin = actual }
        settings.onChange = { [weak self] old, new in self?.settingsChanged(from: old, to: new) }
    }

    private func settingsChanged(from old: EeeilandCore.Settings, to new: EeeilandCore.Settings) {
        if new.displayChoice != old.displayChoice || new.hideFromScreenCapture != old.hideFromScreenCapture {
            coordinator?.rebuild()
        }
        if new.hoverDelay != old.hoverDelay { engine?.hoverDelay = new.hoverDelay }
        if new.enableNowPlaying != old.enableNowPlaying {
            if new.enableNowPlaying {
                media?.start()
            } else {
                presenter?.update(nil)
                media?.stop()
            }
        }
        if new.enableDeviceNotifications != old.enableDeviceNotifications { devices?.settingsChanged() }
        if new.enableLiveWaveform != old.enableLiveWaveform { waveform?.settingsChanged() }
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
        if let settings, settings.settings.launchAtLogin != actual {
            isReconcilingLaunchAtLogin = true
            settings.settings.launchAtLogin = actual
            isReconcilingLaunchAtLogin = false
        }
    }
}
