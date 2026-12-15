import SwiftUI
import EeeilandCore
import EeeilandSystem

/// Grouped form used by every settings pane.
struct SettingsPane<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Form { content }
            .formStyle(.grouped)
            .scrollContentBackground(.visible)
    }
}

/// Secondary explanation under a section.
struct Footnote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Labeled slider with a right-aligned monospaced value.
struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    let format: (Double) -> String

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 10) {
                if let step {
                    Slider(value: $value, in: range, step: step)
                } else {
                    Slider(value: $value, in: range)
                }
                Text(format(value))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 58, alignment: .trailing)
            }
            .frame(maxWidth: 280)
        }
    }
}

/// Toggle with a ▶︎ preview button that plays the sound regardless of the toggle.
struct SoundToggle: View {
    let title: String
    @Binding var isOn: Bool
    let sound: FeedbackSound
    let player: SoundPlayer
    var subtitle: String? = nil

    var body: some View {
        HStack {
            Toggle(isOn: $isOn) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            PreviewSoundButton(sound: sound, player: player)
        }
    }
}

struct PreviewSoundButton: View {
    let sound: FeedbackSound
    let player: SoundPlayer

    var body: some View {
        Button {
            player.play(sound)
        } label: {
            Image(systemName: "play.circle.fill")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.borderless)
        .help("Preview sound")
    }
}

/// A permission's state as a colored dot plus text, with a button that asks or opens System Settings.
struct PermissionRow: View {
    let title: String
    let state: PermissionState
    let request: () -> Void
    let pane: SystemSettingsPane

    var body: some View {
        LabeledContent {
            HStack(spacing: 10) {
                PermissionBadge(state: state)
                switch state {
                case .notDetermined:
                    Button("Allow…", action: request)
                case .denied, .restricted:
                    Button("Open System Settings…") { openSystemSettings(pane) }
                case .granted:
                    EmptyView()
                }
            }
        } label: {
            Text(title)
        }
    }
}

struct PermissionBadge: View {
    let state: PermissionState

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label).foregroundStyle(.secondary)
        }
    }

    private var label: String {
        switch state {
        case .granted: "Allowed"
        case .denied: "Denied"
        case .restricted: "Restricted"
        case .notDetermined: "Not set up"
        }
    }

    private var color: Color {
        switch state {
        case .granted: .green
        case .denied, .restricted: .red
        case .notDetermined: .orange
        }
    }
}

extension PermissionState {
    init(_ bluetooth: BluetoothAuthorization) {
        switch bluetooth {
        case .allowed: self = .granted
        case .denied: self = .denied
        case .restricted: self = .restricted
        case .notDetermined: self = .notDetermined
        }
    }

    init(_ automation: AutomationPermission) {
        switch automation {
        case .granted: self = .granted
        case .denied: self = .denied
        default: self = .notDetermined
        }
    }
}

extension Color {
    /// "#RRGGBB" or "RRGGBB"; nil when malformed.
    init?(hex: String?) {
        guard var s = hex?.trimmingCharacters(in: .whitespaces) else { return nil }
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }
}

/// Builds a `Binding` to one field of the settings, writing through the store.
extension SettingsStore {
    func binding<T>(_ keyPath: WritableKeyPath<EeeilandCore.Settings, T>) -> Binding<T> {
        Binding(get: { self.settings[keyPath: keyPath] }, set: { self.settings[keyPath: keyPath] = $0 })
    }
}

enum SettingsFormat {
    static func seconds(_ v: Double) -> String { String(format: v < 10 ? "%.1f s" : "%.0f s", v) }
    static func minutes(_ v: Double) -> String { "\(Int(v.rounded())) min" }
    static func points(_ v: Double) -> String { String(format: "%+.0f pt", v) }
    static func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
}
