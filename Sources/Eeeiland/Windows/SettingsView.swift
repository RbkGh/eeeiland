import SwiftUI
import EeeilandCore

/// Which settings tab is showing; shared with deep links (`eeeiland://settings/<tab>`).
@MainActor
@Observable
final class SettingsNavigation {
    var tab: SettingsTab = .general
}

extension SettingsTab {
    var title: String {
        switch self {
        case .general: "General"
        case .display: "Display"
        case .gestures: "Gestures"
        case .hud: "HUD"
        case .battery: "Battery"
        case .connectivity: "Connectivity"
        case .focus: "Focus"
        case .nowPlaying: "Now Playing"
        case .calendar: "Calendar & Weather"
        case .lockScreen: "Lock Screen"
        case .sounds: "Sounds"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .display: "display"
        case .gestures: "hand.draw.fill"
        case .hud: "speaker.wave.2.fill"
        case .battery: "battery.100percent"
        case .connectivity: "airpodspro"
        case .focus: "moon.fill"
        case .nowPlaying: "play.fill"
        case .calendar: "calendar"
        case .lockScreen: "lock.fill"
        case .sounds: "bell.fill"
        case .about: "info.circle.fill"
        }
    }

    /// Tile color, in the spirit of System Settings.
    var tint: Color {
        switch self {
        case .general: .gray
        case .display: .blue
        case .gestures: .orange
        case .hud: .pink
        case .battery: .green
        case .connectivity: .blue
        case .focus: .indigo
        case .nowPlaying: .red
        case .calendar: .red
        case .lockScreen: .teal
        case .sounds: .pink
        case .about: .gray
        }
    }

    /// Sidebar groups, separated by dividers.
    static let groups: [[SettingsTab]] = [
        [.general, .display, .gestures],
        [.hud, .battery, .connectivity, .focus, .nowPlaying, .calendar, .lockScreen],
        [.sounds, .about],
    ]
}

/// Everything the settings panes need besides `AppServices`.
struct SettingsActions {
    var openDiagnostics: () -> Void
    var showOnboarding: () -> Void
}

/// The settings window's content: sidebar of tabs, one grouped form per tab.
struct SettingsWindowView: View {
    let services: AppServices
    @Bindable var navigation: SettingsNavigation
    let actions: SettingsActions

    var body: some View {
        NavigationSplitView {
            List(selection: selection) {
                ForEach(Array(SettingsTab.groups.enumerated()), id: \.offset) { _, group in
                    Section {
                        ForEach(group, id: \.self) { tab in
                            SidebarLabel(tab: tab).tag(tab)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 200, ideal: 210, max: 240)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            pane
                .navigationTitle(navigation.tab.title)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 720, idealWidth: 720, minHeight: 520, idealHeight: 520)
    }

    /// `List(selection:)` wants an optional; never let the selection go empty.
    private var selection: Binding<SettingsTab?> {
        Binding(get: { navigation.tab }, set: { if let tab = $0 { navigation.tab = tab } })
    }

    @ViewBuilder private var pane: some View {
        let store = services.settings
        switch navigation.tab {
        case .general: GeneralPane(store: store)
        case .display: DisplayPane(store: store)
        case .gestures: GesturesPane(store: store)
        case .hud: HUDPane(store: store, sounds: services.sounds)
        case .battery: BatteryPane(store: store, sounds: services.sounds)
        case .connectivity: ConnectivityPane(store: store, sounds: services.sounds)
        case .focus: FocusPane(store: store, sounds: services.sounds)
        case .nowPlaying: NowPlayingPane(store: store, openDiagnostics: actions.openDiagnostics)
        case .calendar: CalendarWeatherPane(store: store, calendar: services.calendar, weather: services.weather)
        case .lockScreen: LockScreenPane(store: store, lock: services.lock, keepAwake: services.keepAwake,
                                         sounds: services.sounds)
        case .sounds: SoundsPane(store: store, sounds: services.sounds)
        case .about: AboutPane(store: store, actions: actions)
        }
    }
}

private struct SidebarLabel: View {
    let tab: SettingsTab

    var body: some View {
        Label {
            Text(tab.title)
        } icon: {
            SettingsIconTile(symbol: tab.symbol, tint: tab.tint, size: 20)
        }
    }
}

/// White SF Symbol on a rounded, gently graded color tile.
struct SettingsIconTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 20

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(tint.gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.55, weight: .semibold))
                    .foregroundStyle(.white)
                    .symbolRenderingMode(.monochrome)
            }
            .shadow(color: .black.opacity(0.12), radius: 0.5, y: 0.5)
    }
}
