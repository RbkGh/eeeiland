import SwiftUI

/// Pre-integration shim so the current `AppDelegate` keeps compiling. Delete this file when `AppDelegate`
/// switches to `AppWindows` (it then no longer references `SettingsView`).
@available(*, deprecated, message: "Integration shim: use AppWindows.showSettings(tab:)")
struct SettingsView: View {
    let store: SettingsStore

    var body: some View {
        GeneralPane(store: store)
            .frame(width: 520, height: 480)
    }
}
