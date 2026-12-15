import SwiftUI
import EeeilandCore
import EeeilandSystem

// MARK: General

struct GeneralPane: View {
    @Bindable var store: SettingsStore

    var body: some View {
        SettingsPane {
            Section {
                Toggle("Launch at login", isOn: $store.settings.launchAtLogin)
                Toggle("Hide menu bar icon", isOn: $store.settings.hideMenuBarIcon)
            } header: {
                Text("Startup")
            } footer: {
                Footnote("With the menu bar icon hidden, open Eeeiland again from Finder, Spotlight or Launchpad to show these settings.")
            }

            Section {
                Toggle("Expand on hover", isOn: $store.settings.expandOnHover)
                SliderRow(title: "Hover delay", value: $store.settings.hoverDelay, range: 0.1...1.5, step: 0.05,
                          format: SettingsFormat.seconds)
                    .disabled(!store.settings.expandOnHover)
                Toggle("Expand the idle notch to Home", isOn: $store.settings.expandIdle)
            } header: {
                Text("Interaction")
            } footer: {
                Footnote("Without hover, click the notch to expand it. Home shows the date, your next events and the weather.")
            }

            Section {
                Picker("Preferred activity", selection: $store.settings.idleActivity) {
                    Text("Most recent").tag(IdleActivity.mostRecent)
                    Text("Now Playing").tag(IdleActivity.playing)
                    Text("Calendar").tag(IdleActivity.calendar)
                }
            } header: {
                Text("Live activities")
            } footer: {
                Footnote("When music plays and an event is coming up at the same time, the notch shows this one. The lock screen activity always wins.")
            }

            Section("Feedback") {
                Toggle("Haptic feedback", isOn: $store.settings.hapticFeedback)
            }
        }
    }
}

// MARK: Display

struct DisplayPane: View {
    @Bindable var store: SettingsStore

    var body: some View {
        SettingsPane {
            Section("Screens") {
                Picker("Show on", selection: $store.settings.displayChoice) {
                    Text("Built-in display").tag(DisplayChoice.builtIn)
                    Text("Main display").tag(DisplayChoice.main)
                    Text("All displays").tag(DisplayChoice.all)
                }
                Toggle("Force simulated notch", isOn: $store.settings.forceSimulatedNotch)
            }

            Section {
                PillPreview(widthOffset: store.settings.pillWidthOffset,
                            heightOffset: store.settings.pillHeightOffset,
                            outline: store.settings.contrastOutline)
                SliderRow(title: "Width", value: $store.settings.pillWidthOffset, range: -60...120, step: 1,
                          format: SettingsFormat.points)
                SliderRow(title: "Height", value: $store.settings.pillHeightOffset, range: -8...12, step: 1,
                          format: SettingsFormat.points)
                HStack {
                    Spacer()
                    Button("Reset Size") {
                        store.settings.pillWidthOffset = 0
                        store.settings.pillHeightOffset = 0
                    }
                    .disabled(store.settings.pillWidthOffset == 0 && store.settings.pillHeightOffset == 0)
                }
            } header: {
                Text("Simulated notch")
            } footer: {
                Footnote("Used on displays without a camera notch, and everywhere when “Force simulated notch” is on.")
            }

            Section {
                Toggle("Hide in fullscreen", isOn: $store.settings.hideInFullscreen)
                Toggle("Hide while gaming", isOn: $store.settings.hideWhileGaming)
                Toggle("Hide from screen capture", isOn: $store.settings.hideFromScreenCapture)
            } header: {
                Text("Visibility")
            } footer: {
                Footnote("Gaming means the frontmost app is categorized as a game. Screen recordings and screenshots won't show the notch content.")
            }

            Section {
                Toggle("Contrast outline", isOn: $store.settings.contrastOutline)
                Picker("Expanded background", selection: $store.settings.expandedBackground) {
                    Text("Black").tag(ExpandedBackground.black)
                    Text("Glass").tag(ExpandedBackground.glass)
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Appearance")
            } footer: {
                Footnote("The outline helps the notch stand out on dark wallpapers and in dark apps. Glass needs macOS 26 or later; earlier versions use black.")
            }
        }
    }
}

/// A slice of menu bar with the simulated pill drawn at its real size.
private struct PillPreview: View {
    let widthOffset: Double
    let heightOffset: Double
    let outline: Bool

    var body: some View {
        let pill = NotchLayout.adjustedPill(widthOffset: widthOffset, heightOffset: heightOffset)
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.36, green: 0.45, blue: 0.78), Color(red: 0.72, green: 0.48, blue: 0.70)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Rectangle().fill(.ultraThinMaterial).frame(height: 24)
            HStack(spacing: 14) {
                Image(systemName: "apple.logo")
                Text("Finder").fontWeight(.semibold)
                Text("File")
                Spacer()
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
            }
            .font(.system(size: 11))
            .foregroundStyle(.primary.opacity(0.8))
            .padding(.horizontal, 12)
            .frame(height: 24)
            NotchShape(width: pill.width, height: pill.height, bottomRadius: min(12, pill.height / 2.4),
                       topRadius: 6)
                .fill(.black)
                .overlay {
                    if outline {
                        NotchShape(width: pill.width, height: pill.height, bottomRadius: min(12, pill.height / 2.4),
                                   topRadius: 6)
                            .stroke(.white.opacity(0.12), lineWidth: 1)
                    }
                }
                .animation(.spring(duration: 0.3), value: pill)
        }
        .frame(height: 88)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.separator))
        .accessibilityLabel("Preview of the simulated notch, \(Int(pill.width)) by \(Int(pill.height)) points")
    }
}

// MARK: Gestures

struct GesturesPane: View {
    @Bindable var store: SettingsStore

    var body: some View {
        SettingsPane {
            Section {
                GestureRow(symbol: "arrow.left.and.right", title: "Swipe left or right to skip",
                           detail: "Previous or next track while music shows in the notch.",
                           isOn: $store.settings.swipeToSkip)
                GestureRow(symbol: "arrow.up", title: "Swipe up to dismiss",
                           detail: "Hides the current live activity until it starts again.",
                           isOn: $store.settings.swipeToDismiss)
            } header: {
                Text("Trackpad gestures")
            } footer: {
                Footnote("Swipe with two fingers while the pointer is over the notch. Dismissed activities can be brought back from the menu bar icon (“Restore Dismissed Activities”).")
            }

            Section("Always on") {
                GestureRow(symbol: "arrow.down", title: "Swipe down to expand or cycle",
                           detail: "Expands the notch; when expanded, moves between Home, Now Playing and Calendar.",
                           isOn: nil)
            }
        }
    }
}

private struct GestureRow: View {
    let symbol: String
    let title: String
    let detail: String
    let isOn: Binding<Bool>?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 28, height: 28)
                .background(.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let isOn {
                Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
        }
    }
}

// MARK: HUD

struct HUDPane: View {
    @Bindable var store: SettingsStore
    let sounds: SoundPlayer

    var body: some View {
        SettingsPane {
            Section {
                Toggle("Replace the volume and brightness HUD", isOn: $store.settings.enableHUD)
            } footer: {
                Footnote("Needs Accessibility access to intercept the media keys. Without it, macOS shows its own HUD.")
            }

            Section("Style") {
                HUDPreview(style: store.settings.hudStyle, percentage: store.settings.hudShowPercentage,
                           deviceGlyph: store.settings.hudOutputDeviceGlyph)
                Picker("Progress bar", selection: $store.settings.hudStyle) {
                    Text("White").tag(HUDStyle.white)
                    Text("Accent").tag(HUDStyle.accent)
                    Text("Tinted").tag(HUDStyle.tinted)
                }
                .pickerStyle(.segmented)
                Toggle("Show percentage", isOn: $store.settings.hudShowPercentage)
                Toggle("Show output device", isOn: $store.settings.hudOutputDeviceGlyph)
                SliderRow(title: "Duration", value: $store.settings.hudDuration, range: 0.5...5, step: 0.25,
                          format: SettingsFormat.seconds)
            }
            .disabled(!store.settings.enableHUD)

            Section {
                SoundToggle(title: "Volume feedback sound", isOn: $store.settings.volumeFeedbackSound,
                            sound: .volume, player: sounds)
            } footer: {
                Footnote("Plays when you change the volume, if “Play feedback when volume is changed” is on in System Settings ▸ Sound.")
            }
            .disabled(!store.settings.enableHUD)
        }
    }
}

/// A miniature HUD with a breathing level, styled like the real one.
private struct HUDPreview: View {
    let style: HUDStyle
    let percentage: Bool
    let deviceGlyph: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let level = 0.55 + 0.3 * sin(t * 1.3)
            HStack(spacing: 10) {
                Image(systemName: deviceGlyph ? "airpodspro" : "speaker.wave.2.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 20)
                Spacer(minLength: 60)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.18))
                        Capsule().fill(fill).frame(width: geo.size.width * level)
                    }
                }
                .frame(width: 90, height: 5)
                if percentage {
                    Text("\(Int(level * 100))")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .frame(width: 22, alignment: .trailing)
                }
            }
            .padding(.horizontal, 16)
            .frame(width: 300, height: 34)
            .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14,
                                                             style: .continuous))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .accessibilityHidden(true)
    }

    private var fill: Color {
        switch style {
        case .white: .white
        case .accent: .accentColor
        case .tinted: Color(red: 0.25, green: 0.6, blue: 1)
        }
    }
}

// MARK: Battery

struct BatteryPane: View {
    @Bindable var store: SettingsStore
    let sounds: SoundPlayer

    var body: some View {
        SettingsPane {
            Section {
                Toggle("Battery notifications", isOn: $store.settings.enableBattery)
                Toggle("Show percentage", isOn: $store.settings.batteryShowPercentage)
                    .disabled(!store.settings.enableBattery)
            } footer: {
                Footnote("Shows a notification when you plug in or unplug the charger, and when the battery runs low.")
            }

            Section("Low battery") {
                SliderRow(title: "Warn at", value: $store.settings.lowBatteryThreshold, range: 0.05...0.5,
                          step: 0.05, format: SettingsFormat.percent)
                SoundToggle(title: "Low battery sound", isOn: $store.settings.lowBatterySound,
                            sound: .lowBattery, player: sounds)
                Toggle("Notify when Low Power Mode turns on", isOn: $store.settings.notifyLowPowerMode)
            }
            .disabled(!store.settings.enableBattery)
        }
    }
}

// MARK: Connectivity

struct ConnectivityPane: View {
    @Bindable var store: SettingsStore
    let sounds: SoundPlayer

    var body: some View {
        SettingsPane {
            Section {
                Toggle("Device notifications", isOn: $store.settings.enableDeviceNotifications)
            } footer: {
                Footnote("AirPods, headphones, keyboards and mice show their battery when they connect.")
            }

            Section {
                Toggle("Warn when a device's battery is low", isOn: $store.settings.deviceLowBatteryWarning)
                SoundToggle(title: "Low battery sound", isOn: $store.settings.deviceLowBatterySound,
                            sound: .lowBattery, player: sounds)
                    .disabled(!store.settings.deviceLowBatteryWarning)
            } header: {
                Text("Low battery")
            } footer: {
                Footnote("For connected AirPods and headsets, when any earbud drops below 20%.")
            }
            .disabled(!store.settings.enableDeviceNotifications)

            Section("Permission") {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    PermissionRow(title: "Bluetooth", state: PermissionState(BluetoothAuthorization.current()),
                                  request: { BluetoothPermission.shared.request() }, pane: .bluetooth)
                }
            }
        }
    }
}

// MARK: Focus

struct FocusPane: View {
    @Bindable var store: SettingsStore
    let sounds: SoundPlayer
    @State private var copied = false

    static let exampleLink = "eeeiland://focus?on=1&name=Work"

    var body: some View {
        SettingsPane {
            Section {
                Toggle("Focus notifications", isOn: $store.settings.enableFocus)
            } footer: {
                Footnote("Shows the Focus symbol and name in the notch when a Focus turns on or off.")
            }

            Section {
                SoundToggle(title: "Sound when Sleep Focus turns on", isOn: $store.settings.sleepFocusSound,
                            sound: .sleep, player: sounds)
                Toggle("Show the Focus symbol instead of the waveform", isOn: $store.settings.focusReplacesWaveform)
            } header: {
                Text("While a Focus is on")
            }
            .disabled(!store.settings.enableFocus)

            Section {
                HStack {
                    Text(Self.exampleLink)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                    Spacer()
                    Button(copied ? "Copied" : "Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(Self.exampleLink, forType: .string)
                        copied = true
                        Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
                    }
                }
            } header: {
                Text("Shortcuts automation")
            } footer: {
                Footnote("If a Focus isn't detected, create a personal automation in Shortcuts (“When Work turns on”) with an “Open URLs” action using this link. Use on=0 for the “turns off” automation. Full Disk Access lets Eeeiland read the Focus that is already on at launch.")
            }
        }
    }
}
