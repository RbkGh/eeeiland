import SwiftUI
import EeeilandCore

struct SettingsView: View {
    @Bindable var store: SettingsStore

    var body: some View {
        Form {
            Section("Features") {
                Toggle("Volume and brightness HUD", isOn: $store.settings.enableHUD)
                Toggle("Now Playing", isOn: $store.settings.enableNowPlaying)
                Toggle("Battery notifications", isOn: $store.settings.enableBattery)
                Toggle("Live waveform", isOn: $store.settings.enableLiveWaveform)
                Toggle("Device notifications", isOn: $store.settings.enableDeviceNotifications)
            }
            Section("Behavior") {
                LabeledContent("Hover delay") {
                    HStack {
                        Slider(value: $store.settings.hoverDelay, in: 0.1...1.0)
                        Text(String(format: "%.1f s", store.settings.hoverDelay))
                            .monospacedDigit().frame(width: 40, alignment: .trailing)
                    }
                }
                Stepper(value: lowBatteryPercent, in: 5...50, step: 5) {
                    Text("Low battery threshold: \(lowBatteryPercent.wrappedValue)%")
                }
            }
            Section("Display") {
                Picker("Show on", selection: $store.settings.displayChoice) {
                    Text("Built-in display").tag(DisplayChoice.builtIn)
                    Text("Main display").tag(DisplayChoice.main)
                    Text("All displays").tag(DisplayChoice.all)
                }
                Toggle("Hide from screen capture", isOn: $store.settings.hideFromScreenCapture)
            }
            Section("General") {
                Toggle("Launch at login", isOn: $store.settings.launchAtLogin)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var lowBatteryPercent: Binding<Int> {
        Binding(
            get: { Int((store.settings.lowBatteryThreshold * 100).rounded()) },
            set: { store.settings.lowBatteryThreshold = Double($0) / 100 }
        )
    }
}
