import Foundation
import EeeilandCore

/// Every long-lived manager, handed to views and to managers that need others (e.g. lock-screen widgets).
/// Built once in `AppDelegate`; never replaced.
@MainActor
final class AppServices {
    let settings: SettingsStore
    let engine: NotchEngine
    let sounds: SoundPlayer
    let haptics: Haptics
    let keepAwake: KeepAwakeManager
    let media: MediaManager
    let waveform: WaveformManager
    let hud: HUDManager
    let battery: BatteryManager
    let devices: DeviceManager
    let calendar: CalendarManager
    let weather: WeatherManager
    let focus: FocusManager
    let lock: LockManager

    init(settings: SettingsStore, engine: NotchEngine, sounds: SoundPlayer, haptics: Haptics,
         keepAwake: KeepAwakeManager, media: MediaManager, waveform: WaveformManager, hud: HUDManager,
         battery: BatteryManager, devices: DeviceManager, calendar: CalendarManager, weather: WeatherManager,
         focus: FocusManager, lock: LockManager) {
        self.settings = settings; self.engine = engine; self.sounds = sounds; self.haptics = haptics
        self.keepAwake = keepAwake; self.media = media; self.waveform = waveform; self.hud = hud
        self.battery = battery; self.devices = devices; self.calendar = calendar; self.weather = weather
        self.focus = focus; self.lock = lock
    }
}
