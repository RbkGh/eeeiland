# Eeeiland — Design Spec

**Date:** 2026-10-18
**Status:** Approved in conversation; pending written-spec review
**Background research:** private research notes (not published)

## 1. Intent

Eeeiland is a free, independently written macOS app that turns the MacBook notch (or a simulated
pill on non-notch displays) into a "Dynamic Island", replicating the feature set of a commercial notch app.

- **No licensing of any kind**: no trial, no activation, no license server, no account, no telemetry.
- **No third-party assets or code** are reused. Sounds come from macOS system sounds; devices use SF Symbols.
- **No updater** for now; users rebuild from source.
- Name: **Eeeiland**, bundle ID `com.eeeiland.app`, code lives at the repository root.

### Success criteria for Milestone 1 (M1)
1. The app launches as an agent (no Dock icon) and draws a notch overlay on the selected display(s).
2. Volume and brightness keys show an Eeeiland HUD in the notch; the system OSD does not appear.
3. Playing media (Music, Spotify, browsers) appears as a compact live activity; hovering expands a
   player with artwork, title, artist, scrubber, play/pause/next/previous; song changes quick-peek.
4. Plugging/unplugging power, low battery and low power mode show transient notifications.
5. Missing permissions or private APIs degrade gracefully and are explained in a Diagnostics view.
6. `swift test` passes; `scripts/build.sh` produces a runnable, ad-hoc-signed `Eeeiland.app`.

## 2. Milestones

| Milestone | Scope |
|---|---|
| **M1 (this spec, detailed)** | Notch shell + state engine + gestures; volume/brightness HUD; Now Playing (helper + AppleScript fallback); battery; minimal settings; diagnostics |
| M2 | Live audio waveform (CoreAudio process tap + FFT); AirPods/Bluetooth connectivity and battery |
| M3 | Focus detection; Calendar (events, meeting links, time to leave); Weather via Open-Meteo |
| M4 | Lock-screen widgets (private CGS space), lock/unlock sounds, keep-awake |
| M5 | Full settings UI (all tabs), onboarding with demos, progressive blur, Liquid Glass, polish |

Each later milestone gets its own spec → plan cycle, building on the M1 architecture.

## 3. Constraints

- macOS 15.0+ deployment target; developed on macOS 26 with Swift 6.3 Command Line Tools (no Xcode).
- Swift Package Manager only. A shell script assembles the `.app` bundle and ad-hoc signs it.
- Not sandboxed (required for event taps, MediaRemote, AppleScript to arbitrary apps).
- Ad-hoc signing means macOS may re-prompt for Accessibility after rebuilds — accepted trade-off.
- Private APIs (DisplayServices, MediaRemote, later CGS) are used, always resolved at runtime via
  `dlopen`/`dlsym` behind protocols with public-API fallbacks.

## 4. Architecture

### 4.1 Package targets

| Target | Kind | Depends on | Responsibility |
|---|---|---|---|
| `EeeilandCore` | library | Foundation only | `NotchEngine` state machine, priority/timing rules, models, settings keys, pure math (volume steps, battery thresholds). Fully unit-tested. |
| `EeeilandSystem` | library | Core, AppKit, CoreAudio, IOKit | Protocol-fronted system adapters: `PrivateSymbols` loader, `DisplayBrightness`, `AudioOutput`, `MediaKeyTap`, `PowerSource`, `AppleScriptMedia`, `Capabilities`. |
| `EeeilandShared` | library | Foundation | `@objc` XPC protocols (`NowPlayingHelperProtocol`, `NowPlayingClientProtocol`) and the service name constant. |
| `Eeeiland` | executable | Core, System, Shared | AppKit/SwiftUI app: `AppDelegate`, `NotchCoordinator`, `NotchController`, `NotchPanel`, views, managers, status menu, settings & diagnostics windows. |
| `EeeilandHelper` | executable | Shared | XPC service loading MediaRemote; streams now-playing info and executes commands. |
| `EeeilandCoreTests` | test | Core | Engine and logic tests. |

### 4.2 Bundle layout (produced by `scripts/build.sh`)
```
Eeeiland.app/Contents/
├─ Info.plist                      (LSUIElement, usage descriptions, bundle id com.eeeiland.app)
├─ MacOS/Eeeiland
└─ XPCServices/EeeilandHelper.xpc/Contents/
   ├─ Info.plist                   (XPCService.ServiceType=Application,
   │                                CFBundleIdentifier=com.apple.controlcenter.EeeilandHelper)
   └─ MacOS/EeeilandHelper
```
Both are ad-hoc signed (`codesign -s - --force`); the helper is signed with identifier
`com.apple.controlcenter.EeeilandHelper` so `mediaremoted` serves it on macOS 15.4+.

### 4.3 Data flow
```
System events ──► Managers (@Observable, app target) ──► NotchEngine (Core) ──► NotchPresentation
 (keys, CoreAudio,     Volume/Brightness/Media/Battery        inputs                      │
  IOPS, XPC helper)                                                                       ▼
                                                     NotchCoordinator → NotchController(per display)
                                                                         → NotchPanel + SwiftUI views
```
A single shared `NotchEngine` drives all displays (same content mirrored to each enabled display).

## 5. NotchEngine (EeeilandCore)

### 5.1 Types
```swift
enum NotificationKind: Equatable { case charging(level: Double), lowBattery(level: Double),
                                   lowPowerMode, volume(level: Double, muted: Bool),
                                   brightness(level: Double) }
enum LiveActivity: Equatable { case none, playing }          // M1; later: locked, calendar
enum QuickPeek: Equatable { case none, playing }
enum NotchContent: Equatable { case idle, notification(NotificationKind),
                               quickPeek(QuickPeek), live(LiveActivity) }
struct NotchPresentation: Equatable { var content: NotchContent; var isExpanded: Bool }
```

### 5.2 Inputs
`present(_ kind: NotificationKind, duration: TimeInterval)`, `setLiveActivity(_:)`,
`quickPeek(_:duration:)`, `hoverChanged(_ inside: Bool)`, `tap()`, `swipe(_ dir: SwipeDirection)`,
`collapse()`.

### 5.3 Rules
1. **Priority:** notification > quick peek > live activity > idle.
2. **HUD coalescing:** a volume/brightness notification arriving while one of the same family is
   showing updates the value and extends its timer instead of re-animating.
3. **Restore:** when a notification or peek ends, content recomputes from remaining state
   (the live activity resumes).
4. **Expansion:** hover held for `hoverDelay` (default 0.3 s) or a tap expands only when the content
   is `live(.playing)` or `quickPeek(.playing)` (expanded = media player). Hover exit collapses after
   0.2 s. Swipe down expands, swipe up collapses. While expanded, notifications still take over the
   compact area and expansion resumes afterward.
5. **Swipes left/right** emit an output event `.skipNext` / `.skipPrevious` (handled by MediaManager).
6. **Generations:** every scheduled timer captures a generation number; a firing timer whose
   generation is stale does nothing.
7. **Clock injection:** the engine uses a `Scheduler` protocol (`schedule(after:_:) -> Cancellable`);
   production uses `DispatchQueue.main`, tests use a manual `TestScheduler`.

### 5.4 Outputs
`var presentation: NotchPresentation` (observable via an `onChange` callback) and an
`onAction: (EngineAction) -> Void` for `.skipNext`, `.skipPrevious`.

## 6. Notch window (Eeeiland target)

- **NotchCoordinator** creates one `NotchController` per enabled display. Display choice:
  `builtIn` (default; falls back to main if none), `main`, `all`. Rebuilds on
  `NSApplication.didChangeScreenParametersNotification`.
- **Geometry:** notch rect from `NSScreen.auxiliaryTopLeftArea/RightArea` (gap between them, height
  = `safeAreaInsets.top`). Without a notch: simulated pill 185×32 pt centered at the top.
- **NotchPanel:** borderless, non-activating `NSPanel`, transparent background, `level = .statusBar + 8`,
  `collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]`,
  `sharingType = .none` when "Hide from screen capture" is on. Fixed size 640×260 pt, pinned top-center.
- **Hit testing:** the hosting view's `hitTest` returns nil outside the current shape's frame so
  clicks pass through to underlying apps.
- **NotchShape:** animatable `Shape` (width, height, bottom corner radius, top concave radius).
  Sizes per content: idle = notch size; HUD/notification = notch width + 2×110 pt; live compact =
  notch width + 2×40 pt; expanded = 520×180 pt. Spring animation (response 0.4, damping 0.8).
- **Hover:** `NSTrackingArea` on the shape region. **Swipes:** local + global scroll-wheel monitors
  active only while the pointer is inside the shape; threshold 30 pt accumulated delta, respecting
  natural scrolling.

## 7. Features

### 7.1 HUD replacement
- `MediaKeyTap` (System): `CGEventTap` at `.cgSessionEventTap`, head insert, listening for
  `NX_SYSDEFINED` (type 14) with subtype 8. Decodes key code (`NX_KEYTYPE_SOUND_UP=0`, `DOWN=1`,
  `MUTE=7`, `BRIGHTNESS_UP=2`, `DOWN=3`) and key-down state. Handled keys are swallowed; others pass.
  Re-enables itself on `tapDisabledByTimeout`.
- Step: 1/16 normally; ⌥⇧ held → 1/64 (pure function in Core, tested).
- `AudioOutput` (System): default output device volume (virtual main volume, falling back to
  channel 1/2), mute, and device-change listener.
- `DisplayBrightness` (System): `DisplayServicesGetBrightness/SetBrightness` on the built-in display.
- **Fallbacks:** no Accessibility → tap not installed, system OSD stays; Diagnostics shows
  "Grant Accessibility". DisplayServices unavailable → brightness keys passed through.
- View: icon (speaker glyph by level / sun) on the left, rounded progress bar on the right.

### 7.2 Now Playing
- **Helper** (`EeeilandHelper`): `dlopen` MediaRemote; uses `MRMediaRemoteRegisterForNowPlayingNotifications`,
  `MRMediaRemoteGetNowPlayingInfo`, `MRMediaRemoteGetNowPlayingApplicationIsPlaying`,
  `MRMediaRemoteGetNowPlayingClient` + `MRNowPlayingClientGetBundleIdentifier`,
  `MRMediaRemoteSendCommand`, `MRMediaRemoteSetElapsedTime`. Pushes a plist-safe dictionary
  (title, artist, album, duration, elapsed, timestamp, rate, isPlaying, bundleID, artwork PNG data)
  to the client on every change.
- **XPC protocols** (Shared):
  `NowPlayingHelperProtocol { start(); stop(); send(command: Int); seek(to: Double) }`,
  `NowPlayingClientProtocol { nowPlayingChanged(_ info: [String: Any]?) }`.
- **MediaManager** (app): owns the XPC connection; maps info → `Track` (Core model). Computes
  live elapsed time from `elapsed + (now - timestamp) * rate`. If no info arrives within 3 s of start
  (or the connection is invalidated), switches to `AppleScriptMedia` polling Music and Spotify every
  1 s (only if those apps are running). Sets `setLiveActivity(.playing)` while playing or within
  `idleDuration` (default 5 s) after pause; `quickPeek(.playing, 2 s)` on track change.
- **Views:** compact = artwork (left) + animated simulated waveform bars (right, colored from artwork
  average color). Expanded = artwork, marquee title/artist, scrubber (drag → seek), prev/play-pause/next.

### 7.3 Battery
- `PowerSource` (System): `IOPSNotificationCreateRunLoopSource` + `IOPSCopyPowerSourcesInfo` →
  `BatteryState(level, isCharging, isPluggedIn, hasBattery)`; `NSProcessInfoPowerStateDidChange` for
  low power mode.
- Rules (Core, tested): plugged-in transition → `.charging`; level crossing below threshold
  (default 20%) while unplugged → `.lowBattery` (once per discharge cycle); low power mode turned on →
  `.lowPowerMode`. Duration 2.5 s. Desktops without battery: feature disabled.

### 7.4 Settings, status menu, diagnostics
- `Settings` struct backed by `UserDefaults` (keys in Core): enableHUD, enableNowPlaying,
  enableBattery, hoverDelay, lowBatteryThreshold, displayChoice, hideFromScreenCapture,
  launchAtLogin (`SMAppService.mainApp`).
- Status item menu: Settings…, Diagnostics…, Debug ▸ (Fake volume, Fake brightness, Fake charging,
  Fake low battery, Fake track), Quit.
- Diagnostics window: lists `Capabilities` (event tap, DisplayServices, MediaRemote helper connected,
  AppleScript fallback active) and permissions (Accessibility, Automation) with "Open Settings…"
  buttons deep-linking to `x-apple.systempreferences:` panes.

## 8. Error handling
- Private symbols resolved once at launch into `Capabilities`; each feature checks its capability.
- XPC interruption → reconnect with backoff (1 s, 2 s, 4 s, max 30 s); invalidation → AppleScript fallback.
- AppleScript errors (app not running / not authorized) are logged via `os.Logger` and ignored.
- No force-unwraps on system results; nothing crashes on a missing symbol or permission.

## 9. Testing
- **Unit (swift test, EeeilandCoreTests):** engine priority, restore after notification, HUD
  coalescing, stale generations, quick peek, hover/tap/swipe expansion, swipe actions; volume step
  math; battery transition rules; elapsed-time computation.
- **Manual checklist (docs/testing/m1-manual.md):** real keys, Music, Spotify, Safari YouTube, power
  plug/unplug, multiple displays, permission revocation.

## 10. Out of scope for M1
Live waveform, AirPods, Focus, Calendar, Weather, lock screen, onboarding, full settings tabs,
progressive blur, Liquid Glass, haptics, localization, any updater, any licensing.
