import Foundation
import Observation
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

    @ObservationIgnored private let hud: HUDManager
    @ObservationIgnored private let media: MediaManager

    init(hud: HUDManager, media: MediaManager) {
        self.hud = hud
        self.media = media
        refresh()
    }

    func refresh() {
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
                          detail: fallback ? "Active (may need Automation permission)" : "Not in use",
                          fix: .automation),
        ]
    }
}
