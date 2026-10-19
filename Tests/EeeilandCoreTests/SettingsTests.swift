import Testing
import Foundation
@testable import EeeilandCore

struct SettingsTests {
    func defaults() -> UserDefaults { let n = "test.\(UUID())"; return UserDefaults(suiteName: n)! }
    @Test func emptyDefaultsGiveDefaults() { #expect(Settings.load(from: defaults()) == Settings()) }
    @Test func roundTrips() {
        let d = defaults(); var s = Settings(); s.enableHUD = false; s.hoverDelay = 0.6; s.displayChoice = .all
        s.save(to: d); #expect(Settings.load(from: d) == s)
    }
    @Test func invalidValuesFallBackOrClamp() {
        let d = defaults(); d.set("bogus", forKey: SettingsKey.displayChoice.rawValue)
        d.set(9.0, forKey: SettingsKey.hoverDelay.rawValue); d.set(0.0, forKey: SettingsKey.lowBatteryThreshold.rawValue)
        let s = Settings.load(from: d)
        #expect(s.displayChoice == .builtIn && s.hoverDelay == 2 && s.lowBatteryThreshold == 0.05)
    }
    @Test func nonFiniteValuesFallBackToDefaults() {
        let d = defaults()
        d.set(Double.nan, forKey: SettingsKey.hoverDelay.rawValue)
        d.set(Double.infinity, forKey: SettingsKey.lowBatteryThreshold.rawValue)
        let s = Settings.load(from: d)
        #expect(s.hoverDelay == Settings().hoverDelay && s.lowBatteryThreshold == Settings().lowBatteryThreshold)
    }
    @Test func newKeysRoundTrip() {
        let d = defaults(); var s = Settings()
        #expect(s.enableLiveWaveform && s.enableDeviceNotifications)
        s.enableLiveWaveform = false; s.enableDeviceNotifications = false
        s.save(to: d)
        let loaded = Settings.load(from: d)
        #expect(loaded == s && !loaded.enableLiveWaveform && !loaded.enableDeviceNotifications)
    }
}
