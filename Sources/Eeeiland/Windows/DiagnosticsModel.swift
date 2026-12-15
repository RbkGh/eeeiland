import Foundation
import Observation
import EeeilandCore
import EeeilandSystem

struct DiagnosticRow: Identifiable {
    let id: String
    let title: String
    let ok: Bool
    let detail: String
    let fix: SystemSettingsPane?
}

@MainActor
@Observable
final class DiagnosticsModel {
    private(set) var rows: [DiagnosticRow] = []

    /// Nil only through the pre-integration shim `init(hud:media:waveform:)`; then the M3–M5 rows are skipped.
    @ObservationIgnored private let services: AppServices?
    @ObservationIgnored private let hud: HUDManager
    @ObservationIgnored private let media: MediaManager
    @ObservationIgnored private let waveform: WaveformManager
    @ObservationIgnored private var timer: Timer?
    /// Last Automation result per target app (nil until the first probe finishes).
    @ObservationIgnored private var automation: [AutomationPermission]?
    @ObservationIgnored private var isProbingAutomation = false
    @ObservationIgnored private let automationQueue = DispatchQueue(label: "com.eeeiland.app.automation-probe",
                                                                    qos: .utility)

    init(services: AppServices) {
        self.services = services
        self.hud = services.hud
        self.media = services.media
        self.waveform = services.waveform
        refresh()
    }

    @available(*, deprecated, message: "Integration shim: use init(services:) (see AppWindows.showDiagnostics)")
    init(hud: HUDManager, media: MediaManager, waveform: WaveformManager) {
        self.services = nil
        self.hud = hud
        self.media = media
        self.waveform = waveform
        refresh()
    }

    /// Refreshes now and every 2 s until `stop()`.
    func start() {
        refresh()
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        buildRows()
        probeAutomation()
    }

    /// Asks for the Automation state off the main thread (Apple Events can block); one probe at a time.
    private func probeAutomation() {
        guard !isProbingAutomation else { return }
        isProbingAutomation = true
        automationQueue.async { [weak self] in
            let results = AutomationProbe.targets.map { AutomationProbe.permission(bundleID: $0.bundleID) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isProbingAutomation = false
                    self.automation = results
                    self.buildRows()
                }
            }
        }
    }

    private func buildRows() {
        let caps = Capabilities.probe()
        let tap = hud.isTapInstalled
        let helper = media.isHelperConnected
        let fallback = media.isFallbackActive
        rows = [
            DiagnosticRow(id: "tap", title: "Event tap", ok: tap,
                          detail: tap ? "Installed" : "Not installed; media keys use the system HUD",
                          fix: tap ? nil : .accessibility),
            DiagnosticRow(id: "accessibility", title: "Accessibility", ok: caps.accessibility,
                          detail: caps.accessibility ? "Granted" : "Not granted",
                          fix: caps.accessibility ? nil : .accessibility),
            DiagnosticRow(id: "displayServices", title: "DisplayServices", ok: caps.displayServices,
                          detail: caps.displayServices ? "Available" : "Unavailable; brightness keys are not replaced",
                          fix: nil),
            DiagnosticRow(id: "helper", title: "MediaRemote helper", ok: helper,
                          detail: helper ? "Connected" : "Not connected", fix: nil),
            DiagnosticRow(id: "appleScript", title: "AppleScript fallback", ok: true,
                          detail: fallback ? "Active (uses Automation for Music and Spotify)" : "Not in use",
                          fix: nil),
            automationRow,
            audioCaptureRow,
            bluetoothRow,
        ] + systemFeatureRows
    }

    private var systemFeatureRows: [DiagnosticRow] {
        guard let services else { return [] }
        return [
            permissionRow(id: "calendar", title: "Calendar", state: services.calendar.authorization,
                          granted: "Full access", pane: .calendars),
            permissionRow(id: "location", title: "Location", state: services.weather.locationAuthorization,
                          granted: "Allowed", pane: .location),
            focusRow(services),
            lockSpaceRow(services),
            keepAwakeRow(services),
        ]
    }

    /// "Not determined" is OK (nothing asked yet) but still offers the pane.
    private func permissionRow(id: String, title: String, state: PermissionState, granted: String,
                               pane: SystemSettingsPane) -> DiagnosticRow {
        switch state {
        case .granted:
            return DiagnosticRow(id: id, title: title, ok: true, detail: granted, fix: nil)
        case .denied:
            return DiagnosticRow(id: id, title: title, ok: false, detail: "Denied", fix: pane)
        case .restricted:
            return DiagnosticRow(id: id, title: title, ok: false, detail: "Restricted", fix: pane)
        case .notDetermined:
            return DiagnosticRow(id: id, title: title, ok: true, detail: "Not determined", fix: pane)
        }
    }

    /// Live detection runs from the unified log; Full Disk Access only adds the Focus active at launch.
    private func focusRow(_ services: AppServices) -> DiagnosticRow {
        let readable = FocusDatabaseProbe.isReadable
        let initial = readable ? "initial state readable"
                               : "initial state at launch needs Full Disk Access"
        if !services.settings.settings.enableFocus {
            return DiagnosticRow(id: "focus", title: "Focus detection", ok: true, detail: "Off in Settings", fix: nil)
        }
        if services.focus.isMonitoring {
            return DiagnosticRow(id: "focus", title: "Focus detection", ok: true, detail: "Monitoring · \(initial)",
                                 fix: readable ? nil : .fullDiskAccess)
        }
        return DiagnosticRow(id: "focus", title: "Focus detection", ok: false,
                             detail: "Not monitoring; use the eeeiland://focus deep link from Shortcuts", fix: nil)
    }

    private func lockSpaceRow(_ services: AppServices) -> DiagnosticRow {
        let available = services.lock.isLockSpaceAvailable
        return DiagnosticRow(id: "lockSpace", title: "Lock-screen space", ok: available,
                             detail: available ? "Available" : "Unavailable; lock-screen widgets are off",
                             fix: nil)
    }

    private func keepAwakeRow(_ services: AppServices) -> DiagnosticRow {
        let on = services.keepAwake.isOn
        return DiagnosticRow(id: "keepAwake", title: "Keep awake", ok: true,
                             detail: on ? "On; the display will not sleep" : "Off", fix: nil)
    }

    /// e.g. "Music: Granted · Spotify: Unknown (app not running)". Not OK (with a fix) only when an app is denied.
    private var automationRow: DiagnosticRow {
        guard let automation else {
            return DiagnosticRow(id: "automation", title: "Automation", ok: true, detail: "Checking…", fix: nil)
        }
        let detail = zip(AutomationProbe.targets, automation)
            .map { "\($0.name): \($1.label)" }
            .joined(separator: " · ")
        let denied = automation.contains(.denied)
        return DiagnosticRow(id: "automation", title: "Automation", ok: !denied, detail: detail,
                             fix: denied ? .automation : nil)
    }

    /// A denied (or unanswered) System Audio Recording permission is not reported as an error: the tap
    /// runs and delivers exact silence, which `WaveformManager.receivingAudio` turns false after a while.
    private var audioCaptureRow: DiagnosticRow {
        if waveform.isCapturing {
            if waveform.receivingAudio {
                return DiagnosticRow(id: "audioCapture", title: "Audio capture", ok: true,
                                     detail: "Running", fix: nil)
            }
            return DiagnosticRow(id: "audioCapture", title: "Audio capture", ok: false,
                                 detail: "Running, no audio received — check System Audio Recording",
                                 fix: .audioCapture)
        }
        if let status = waveform.lastError {
            return DiagnosticRow(id: "audioCapture", title: "Audio capture", ok: false,
                                 detail: "Failed (OSStatus \(status))", fix: .audioCapture)
        }
        return DiagnosticRow(id: "audioCapture", title: "Audio capture", ok: true,
                             detail: "Not running (starts while media plays)", fix: nil)
    }

    private var bluetoothRow: DiagnosticRow {
        switch BluetoothAuthorization.current() {
        case .allowed:
            return DiagnosticRow(id: "bluetooth", title: "Bluetooth", ok: true, detail: "Allowed", fix: nil)
        case .denied:
            return DiagnosticRow(id: "bluetooth", title: "Bluetooth", ok: false, detail: "Denied", fix: .bluetooth)
        case .restricted:
            return DiagnosticRow(id: "bluetooth", title: "Bluetooth", ok: false, detail: "Restricted", fix: .bluetooth)
        case .notDetermined:
            return DiagnosticRow(id: "bluetooth", title: "Bluetooth", ok: true, detail: "Not determined",
                                 fix: .bluetooth)
        }
    }
}
