# Eeeiland M2 — Live Waveform and Bluetooth Devices

**Date:** 2026-10-19
**Builds on:** `docs/superpowers/specs/2026-10-18-eeeiland-design.md` (M1, implemented on `main`)
**Background:** private research notes (not published) §4.2 (waveform), connectivity section
**Status:** written without a question round, at the user's request ("start with m2"). Every decision below is the author's call unless marked as already fixed by the M1 spec.

## 1. Intent

M2 adds the two features M1 deferred:

1. **Live audio waveform.** The compact Now Playing bars move with the real audio instead of the simulated animation.
2. **Bluetooth devices.** Connecting or disconnecting AirPods and other Bluetooth devices shows a transient notification in the notch, including AirPods battery levels when the system exposes them.

Everything from the M1 spec still applies: no licensing, no telemetry, no third-party assets, SwiftPM only, private APIs behind runtime checks with fallbacks, and Core logic unit-tested with the injected scheduler.

### Success criteria
1. While media plays and the compact activity is visible, the bars follow the system audio within ~100 ms. With capture unavailable or disabled, the M1 simulated bars still appear.
2. Audio capture runs only while it is needed and stops within 2 s of no longer being needed.
3. Connecting AirPods shows a notification with the right AirPods symbol and left/right (and case, when known) battery. Other devices show a generic symbol for their type. Disconnecting shows a short "Disconnected" notification.
4. Devices already connected when Eeeiland launches don't notify. A disconnect followed by a reconnect within 3 s produces no notifications.
5. Missing permissions (audio capture, Bluetooth) degrade gracefully and appear in Diagnostics.
6. `scripts/test.sh` passes; `scripts/build.sh` produces a runnable app.

## 2. Live waveform

### 2.1 Capture (EeeilandSystem, `AudioTap`)
- **Source: the global system mix, excluding Eeeiland itself.** `CATapDescription(stereoGlobalTapButExcludeProcesses: [ownProcessObject])`, where the own process object comes from `kAudioHardwarePropertyTranslatePIDToProcessObject` on `getpid()`. Per-app isolation (tapping only the Now Playing app's processes) is a non-goal for M2: browsers play audio from helper processes, and matching them reliably is its own problem.
- Tap muted behavior: `.unmuted` (the user must keep hearing audio). Tap is private (`isPrivate = true`).
- `AudioHardwareCreateProcessTap` → a **private aggregate device** created with `AudioHardwareCreateAggregateDevice`, keys: unique UID, `kAudioAggregateDeviceIsPrivateKey: true`, `kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: tapUID]]`, `kAudioAggregateDeviceTapAutoStartKey: true`, main sub-device = current default output device UID.
- `AudioDeviceCreateIOProcIDWithBlock` on a dedicated serial queue; the block downmixes to mono float and writes into a lock-free single-producer ring buffer (power of two, 8192 samples). No allocation, locks or logging in the IO block.
- `stop()` tears down in reverse order: `AudioDeviceStop`, `AudioDeviceDestroyIOProcID`, `AudioHardwareDestroyAggregateDevice`, `AudioHardwareDestroyProcessTap`. Every step tolerates a failed earlier step.
- Default output device change while running → restart the tap (re-create the aggregate on the new device).
- Permission: macOS asks for audio-capture consent on first tap creation; Info.plist gets `NSAudioCaptureUsageDescription` = "Eeeiland shows a live waveform of the audio that is playing." Creation failure is reported with its `OSStatus`; nothing crashes.

### 2.2 Analysis (EeeilandCore, pure and tested)
- `SpectrumAnalyzer(sampleRate:bandCount:fftSize: 1024)`: Hann window → real FFT (Accelerate `vDSP.FFT`, which is Foundation-adjacent; Accelerate is allowed in Core for this file — **author's call**, it's pure math with no system services) → magnitudes → `bandCount` log-spaced bands between 60 Hz and 12 kHz → each band's peak bin magnitude, normalized so a full-scale sine reads 0 dB, in dB mapped linearly from -60 dB…0 dB to 0…1 and clamped.
- `BandSmoother(attack: 0.6, decay: 0.15)`: per frame, `level += (target - level) * (target > level ? attack : decay)`.
- Analysis runs at 30 Hz on a utility queue reading the latest 1024 samples from the ring buffer; results are published to the main actor.
- Band count is 4 (matches the M1 compact bars).

### 2.3 When capture runs (EeeilandCore, `WaveformPolicy`, tested)
Capture is wanted when **all** hold: the live-waveform setting is on; the presentation content is `live(.playing)` or `quickPeek(.playing)` (expanded or not); the current track `isPlaying`. When it stops being wanted, capture stops after a 2 s grace period (cancelled if it becomes wanted again), so pause/resume and notifications over the activity don't churn the tap.

### 2.4 View
`ActivityBars` gains a `levels: [Double]?` input. Non-nil → bar heights follow the levels (min height 15 %, spring-free linear animation at 30 Hz). Nil → the M1 simulated animation. Tint unchanged (artwork average color). The expanded player does not show a waveform in M2.

## 3. Bluetooth devices

### 3.1 Monitoring (EeeilandSystem, `BluetoothMonitor`)
- IOBluetooth: `IOBluetoothDevice.register(forConnectNotifications:selector:)`, plus `register(forDisconnectNotification:selector:)` on each connected device. Delivered on the main thread.
- Snapshot of each device: address, name, major/minor device class, and (when available) Apple product ID and battery.
- **Battery (private, guarded):** `batteryPercentLeft`, `batteryPercentRight`, `batteryPercentCase`, `batteryPercentSingle` read via `responds(to:)` + KVC on `IOBluetoothDevice`; 0 means unknown. Product ID via the private `productID` key the same way. Missing selectors → no battery, generic classification.
- Info.plist gets `NSBluetoothAlwaysUsageDescription` = "Eeeiland shows a notification when your AirPods and other Bluetooth devices connect." Bluetooth authorization is read with `CBManager.authorization` (CoreBluetooth, no manager instance needed).

### 3.2 Models and rules (EeeilandCore, tested)
- `BluetoothDevice { address: String; name: String; kind: DeviceKind; battery: DeviceBattery? }`, Equatable + Sendable. `DeviceBattery { left, right, case, single: Int? }` (percent, nil = unknown).
- `DeviceKind`: `airpods, airpodsPro, airpodsMax, beats, headphones, speaker, keyboard, mouse, trackpad, gamepad, other`. Classification: Apple product ID table first (AirPods 2/3/4, AirPods Pro 1/2, AirPods Max, Beats models as known), then name contains ("AirPods Pro", "AirPods Max", "AirPods", "Beats"), then device class (audio/headphones → headphones, audio/loudspeaker → speaker, peripheral keyboard/pointing → keyboard/mouse, gamepad). The builder fills the product ID table from public sources and notes the source in a comment.
- SF Symbol per kind: `airpods`, `airpodspro`, `airpodsmax`, `beats.headphones`, `headphones`, `hifispeaker`, `keyboard`, `magicmouse`, `rectangle.and.hand.point.up.left`, `gamecontroller`, `dot.radiowaves.left.and.right`. The app verifies each with `NSImage(systemSymbolName:)` and falls back to the last one.
- `DevicePresenter` (uses the injected `Scheduler`):
  - Devices reported in the initial snapshot at start are recorded and never notify.
  - Connect → wait up to 2 s for battery to appear (re-read every 0.5 s), then present `.deviceConnected(device)` for 3 s. If battery never appears, present without it.
  - Disconnect → present `.deviceDisconnected(device)` for 2 s, after a 3 s hold. A reconnect of the same address during the hold cancels both the disconnect and the reconnect notification.
- `NotificationKind` gains `.deviceConnected(BluetoothDevice)` and `.deviceDisconnected(BluetoothDevice)`. They use the notification width. No coalescing with HUDs (a different family replaces, as in M1).
- Battery text: AirPods with both buds → "L 80%  R 75%"; one bud known → that value alone ("80%"); single battery → "80%"; no battery → "Connected". The case battery is not shown (non-goal, §5).

### 3.3 View
`DeviceNotificationView`: symbol in the left wing (white; 50 % opacity when disconnected), text in the right wing: battery text, or "Disconnected". Name is not shown in the compact notification (the wings are ~90 pt); a device without a recognizable symbol shows its name instead of "Connected", truncated.

## 4. Settings, Diagnostics, Debug
- Settings (Core keys + Settings window toggles): `enableLiveWaveform` (default on), `enableDeviceNotifications` (default on). Both apply live.
- Diagnostics rows: **Audio capture** ("Running", "Not running", "Failed (OSStatus n)" with an Open Settings… button to the Screen & System Audio Recording pane), **Bluetooth** ("Allowed", "Denied", "Not determined" with Open Settings… to the Bluetooth privacy pane).
- Debug menu: "Fake AirPods connected" (AirPods Pro, L 80 R 75), "Fake AirPods disconnected".
- Durations: `deviceConnected = 3`, `deviceDisconnected = 2`, `deviceBatteryWait = 2`, `deviceFlapHold = 3`, `waveformGrace = 2`, `waveformFrame = 1/30`.

## 5. Non-goals for M2
Per-app audio isolation; waveform in the expanded player; a persistent "AirPods connected" live activity; low AirPods battery warnings; ear detection; device switching; showing the case battery; sounds; haptics.

## 6. Testing
- **Unit:** spectrum bands (silence → all 0; a 1 kHz sine lands in the band containing 1 kHz with the highest value; 100 Hz + 5 kHz sines → bands 0 and 3 exceed bands 1 and 2), smoother attack/decay, waveform policy (wanted/unwanted/grace/cancel), device classification (product ID, name, class fallbacks), battery text, device presenter (initial snapshot ignored, battery wait, flap suppression, disconnect hold), settings round-trip for the new keys.
- **Manual** (append to `docs/testing/m1-manual.md` as an M2 section, or a new `docs/testing/m2-manual.md`): waveform with Music/Spotify/YouTube, capture consent prompt and denial, AirPods connect/disconnect with battery, a Bluetooth keyboard/mouse, flapping, devices present at launch, Diagnostics rows, settings toggles live.
