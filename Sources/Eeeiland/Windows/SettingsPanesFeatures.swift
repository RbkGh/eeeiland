import SwiftUI
import EeeilandCore
import EeeilandSystem

// MARK: Now Playing

struct NowPlayingPane: View {
    @Bindable var store: SettingsStore
    let openDiagnostics: () -> Void

    var body: some View {
        SettingsPane {
            Section {
                Toggle("Now Playing", isOn: $store.settings.enableNowPlaying)
            } footer: {
                Footnote("Shows what's playing in Music, Spotify, browsers and other apps that report to Control Center.")
            }

            Group {
                Section {
                    Toggle("Live waveform", isOn: $store.settings.enableLiveWaveform)
                    Picker("Colors", selection: $store.settings.mediaColorStyle) {
                        Text("Artwork").tag(MediaColorStyle.colored)
                        Text("Monochrome").tag(MediaColorStyle.mono)
                    }
                    .pickerStyle(.segmented)
                    Toggle("Flip artwork on track change", isOn: $store.settings.artworkFlip)
                    Toggle("Extra controls", isOn: $store.settings.showExtraControls)
                } header: {
                    Text("Appearance")
                } footer: {
                    Footnote("The live waveform follows the audio and needs System Audio Recording permission. Extra controls (favorite, shuffle, repeat, copy link) work with Music and Spotify.")
                }

                Section {
                    Toggle("Peek when the track changes", isOn: $store.settings.peekOnMediaChange)
                    SliderRow(title: "Hide after pausing", value: $store.settings.mediaIdleDuration, range: 1...60,
                              step: 1, format: SettingsFormat.seconds)
                    Toggle("Hide while the playing app is in front", isOn: $store.settings.hideWhileSourceActive)
                } header: {
                    Text("Behavior")
                }

                Section {
                    LabeledContent("Permissions") {
                        Button("Open Diagnostics…", action: openDiagnostics)
                    }
                } footer: {
                    Footnote("Diagnostics shows the Automation and audio capture state for Music and Spotify.")
                }
            }
            .disabled(!store.settings.enableNowPlaying)
        }
    }
}

// MARK: Calendar & Weather

private struct CalendarItem: Identifiable {
    let id: String
    let title: String
    let color: Color
}

struct CalendarWeatherPane: View {
    @Bindable var store: SettingsStore
    let calendar: CalendarManager
    let weather: WeatherManager
    @State private var city = ""
    @FocusState private var cityFocused: Bool

    var body: some View {
        SettingsPane {
            calendarSections
            weatherSections
        }
        .onAppear { city = store.settings.weatherCity }
        .onDisappear(perform: commitCity)
    }

    @ViewBuilder private var calendarSections: some View {
        Section {
            Toggle("Calendar", isOn: $store.settings.enableCalendar)
            PermissionRow(title: "Calendar access", state: calendar.authorization,
                          request: { calendar.requestAccess() }, pane: .calendars)
        } header: {
            Text("Calendar")
        } footer: {
            Footnote("Upcoming events appear in the notch shortly before they start, with a Join button for video calls.")
        }

        if calendar.authorization == .granted, !calendarItems.isEmpty {
            Section("Show events from") {
                ForEach(calendarItems) { item in
                    Toggle(isOn: included(item.id)) {
                        HStack(spacing: 8) {
                            Circle().fill(item.color).frame(width: 9, height: 9)
                            Text(item.title)
                        }
                    }
                }
            }
            .disabled(!store.settings.enableCalendar)
        }

        Section {
            SliderRow(title: "Show events", value: $store.settings.eventLeadMinutes, range: 1...60, step: 1,
                      format: { "\(Int($0.rounded())) min" })
            Toggle("Keep showing during the event", isOn: $store.settings.activityDuringEvents)
            Picker("Open events in", selection: $store.settings.calendarApp) {
                Text("Calendar").tag(CalendarApp.calendar)
                Text("Fantastical").tag(CalendarApp.fantastical)
                Text("Notion Calendar").tag(CalendarApp.notion)
            }
        } header: {
            Text("Upcoming events")
        } footer: {
            Footnote("“Show events” is how many minutes before the start the event becomes the notch's live activity.")
        }
        .disabled(!store.settings.enableCalendar)

        Section {
            Toggle("Time to leave", isOn: $store.settings.timeToLeave)
            Picker("Travel by", selection: $store.settings.transportType) {
                Label("Car", systemImage: "car.fill").tag(TransportType.drive)
                Label("Walking", systemImage: "figure.walk").tag(TransportType.walk)
                Label("Transit", systemImage: "tram.fill").tag(TransportType.transit)
            }
            .disabled(!store.settings.timeToLeave)
            SliderRow(title: "Extra time", value: $store.settings.leaveBufferMinutes, range: 0...60, step: 1,
                      format: SettingsFormat.minutes)
                .disabled(!store.settings.timeToLeave)
        } header: {
            Text("Time to leave")
        } footer: {
            Footnote("For events with a location, Eeeiland estimates the travel time from where you are and tells you when to leave. Needs Location access.")
        }
        .disabled(!store.settings.enableCalendar)
    }

    @ViewBuilder private var weatherSections: some View {
        Section {
            Toggle("Weather", isOn: $store.settings.enableWeather)
            Picker("Temperature", selection: $store.settings.temperatureUnit) {
                Text("Automatic").tag(TemperatureUnit.auto)
                Text("Celsius (°C)").tag(TemperatureUnit.celsius)
                Text("Fahrenheit (°F)").tag(TemperatureUnit.fahrenheit)
            }
            .disabled(!store.settings.enableWeather)
            PermissionRow(title: "Location access", state: weather.locationAuthorization,
                          request: { weather.requestLocationAccess() }, pane: .location)
            TextField("City", text: $city, prompt: Text("Used when location is off"))
                .focused($cityFocused)
                .onSubmit(commitCity)
                .onChange(of: cityFocused) { _, focused in if !focused { commitCity() } }
                .disabled(!store.settings.enableWeather)
        } header: {
            Text("Weather")
        } footer: {
            Footnote("Weather appears on the Home view and the lock screen. Forecasts come from Open-Meteo; without Location access the city above is used.")
        }
    }

    private func commitCity() {
        let trimmed = city.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed != store.settings.weatherCity { store.settings.weatherCity = trimmed }
    }

    private var calendarItems: [CalendarItem] {
        calendar.calendars.map { CalendarItem(id: $0.id, title: $0.title, color: Color(hex: $0.colorHex) ?? .accentColor) }
    }

    private func included(_ id: String) -> Binding<Bool> {
        Binding(
            get: { !store.settings.excludedCalendarIDs.contains(id) },
            set: { include in
                var excluded = store.settings.excludedCalendarIDs.filter { $0 != id }
                if !include { excluded.append(id) }
                store.settings.excludedCalendarIDs = excluded
            })
    }
}

// MARK: Lock Screen

struct LockScreenPane: View {
    @Bindable var store: SettingsStore
    let lock: LockManager
    @Bindable var keepAwake: KeepAwakeManager
    let sounds: SoundPlayer

    var body: some View {
        SettingsPane {
            Section {
                Toggle("Show on the lock screen", isOn: $store.settings.enableLockScreen)
                SoundToggle(title: "Lock and unlock sounds", isOn: $store.settings.lockSounds,
                            sound: .lock, player: sounds)
            } footer: {
                Footnote("A lock symbol shows in the notch while the Mac is locked, and an unlock animation when you come back.")
            }

            Section {
                Toggle("Widgets", isOn: $store.settings.lockScreenWidgets)
                Group {
                    Toggle("Now Playing", isOn: $store.settings.lockWidgetNowPlaying)
                    Toggle("Battery", isOn: $store.settings.lockWidgetBattery)
                    Toggle("Connected devices", isOn: $store.settings.lockWidgetDevices)
                    Toggle("Next event", isOn: $store.settings.lockWidgetCalendar)
                    Toggle("Weather", isOn: $store.settings.lockWidgetWeather)
                    Toggle("Focus", isOn: $store.settings.lockWidgetFocus)
                }
                .padding(.leading, 14)
                .disabled(!store.settings.lockScreenWidgets)
            } header: {
                Text("Lock screen widgets")
            } footer: {
                Footnote(lock.isLockSpaceAvailable
                         ? "A card with these widgets appears below the clock while the Mac is locked."
                         : "This version of macOS doesn't offer the lock-screen space Eeeiland needs, so widgets are off. See Diagnostics.")
            }
            .disabled(!store.settings.enableLockScreen)

            Section {
                Toggle("Keep awake", isOn: Binding(get: { keepAwake.isOn }, set: { keepAwake.set($0) }))
            } header: {
                Text("Power")
            } footer: {
                Footnote("Keeps the display from sleeping until you turn it off. Also available from the menu bar icon and with eeeiland://keep-awake.")
            }
        }
    }
}

// MARK: Sounds

struct SoundsPane: View {
    @Bindable var store: SettingsStore
    let sounds: SoundPlayer

    var body: some View {
        SettingsPane {
            Section {
                Toggle("Play sounds", isOn: $store.settings.soundsEnabled)
            } footer: {
                Footnote("Eeeiland uses the sounds that come with macOS. Press ▶︎ to preview one.")
            }

            Group {
                Section("System") {
                    SoundToggle(title: "Lock and unlock", isOn: $store.settings.lockSounds, sound: .lock, player: sounds)
                    SoundToggle(title: "Volume feedback", isOn: $store.settings.volumeFeedbackSound,
                                sound: .volume, player: sounds)
                    SoundToggle(title: "Sleep Focus", isOn: $store.settings.sleepFocusSound, sound: .sleep,
                                player: sounds)
                }
                Section("Battery") {
                    SoundToggle(title: "Mac low battery", isOn: $store.settings.lowBatterySound, sound: .lowBattery,
                                player: sounds)
                    SoundToggle(title: "Device low battery", isOn: $store.settings.deviceLowBatterySound,
                                sound: .lowBattery, player: sounds, subtitle: "AirPods and headsets")
                }
                Section("Calendar") {
                    SoundToggle(title: "Upcoming event", isOn: $store.settings.eventSound, sound: .event,
                                player: sounds)
                    SoundToggle(title: "Time to leave", isOn: $store.settings.timeToLeaveSound, sound: .directions,
                                player: sounds)
                    SoundToggle(title: "Hourly chime", isOn: $store.settings.hourlyChime, sound: .chime,
                                player: sounds, subtitle: "On the hour, every hour")
                }
            }
            .disabled(!store.settings.soundsEnabled)
        }
    }
}

// MARK: About

struct AboutPane: View {
    @Bindable var store: SettingsStore
    let actions: SettingsActions
    @State private var confirmingReset = false

    private var version: String {
        let info = Bundle.main.infoDictionary
        guard let short = info?["CFBundleShortVersionString"] as? String else { return "Development build" }
        let build = info?["CFBundleVersion"] as? String
        return build.map { "Version \(short) (\($0))" } ?? "Version \(short)"
    }

    var body: some View {
        SettingsPane {
            Section {
                VStack(spacing: 10) {
                    SettingsIconTile(symbol: "capsule.fill", tint: .black, size: 72)
                        .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                    Text("Eeeiland").font(.title2.weight(.semibold))
                    Text(version).font(.callout).foregroundStyle(.secondary)
                    Text("Live activities, HUDs and notifications in your Mac's notch.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }

            Section {
                LabeledContent("Permissions and system features") {
                    Button("Open Diagnostics…", action: actions.openDiagnostics)
                }
                LabeledContent("Welcome tour") {
                    Button("Reset Onboarding", action: actions.showOnboarding)
                }
            } footer: {
                Footnote("Reset Onboarding shows the welcome tour again, where you can grant permissions one by one.")
            }

            Section {
                LabeledContent("Restore every option to its default") {
                    Button("Reset All Settings…", role: .destructive) { confirmingReset = true }
                }
            }
        }
        .sheet(isPresented: $confirmingReset) {
            ResetConfirmationSheet(
                onCancel: { confirmingReset = false },
                onReset: {
                    var fresh = EeeilandCore.Settings()
                    fresh.hasCompletedOnboarding = store.settings.hasCompletedOnboarding
                    store.settings = fresh
                    confirmingReset = false
                })
        }
    }
}

private struct ResetConfirmationSheet: View {
    let onCancel: () -> Void
    let onReset: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "arrow.counterclockwise.circle.fill")
                .font(.system(size: 40))
                .foregroundStyle(.orange)
            Text("Reset all settings?").font(.headline)
            Text("Every option goes back to its default, including launch at login and the menu bar icon. Permissions you granted in System Settings are kept.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                    .frame(maxWidth: .infinity)
                Button("Reset", role: .destructive, action: onReset)
                    .keyboardShortcut(.defaultAction)
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 340)
    }
}
