# Eeeiland M3–M5 — Feature Completion

**Date:** 2026-12-15
**Builds on:** the M1 and M2 specs (implemented on `main`) and private research notes (not published).
**Status:** written without a question round. The user asked to "complete the full feature set and make the
experience just like the reference app" and then to "just dive in and complete all". Every decision here is the author's
call unless the M1 spec had already fixed it.

## 1. Intent

Finish every remaining milestone (M3 Focus, Calendar, Weather; M4 lock screen, sounds, keep-awake; M5 full
settings, onboarding, polish) and close the gaps between what M1/M2 shipped and the reference app feature inventory
(report Appendix A), so that using Eeeiland feels like using the reference app:

- the notch is always "alive": hovering an idle notch opens a home view (date, next events, weather), not nothing;
- several live activities coexist (media, upcoming event, lock) and the notch picks one, with swipes to
  dismiss and cycle;
- every transient system event (Focus, time to leave, low AirPods battery, lock/unlock) has a notification;
- the settings window has one tab per area, and first launch walks through the permissions with live demos.

Unchanged from M1/M2: no licensing, no telemetry, no updater, **no third-party assets** (sounds come from
`/System/Library/Sounds`, devices use SF Symbols), SwiftPM only, private APIs resolved at runtime behind
protocols with fallbacks, Core logic unit-tested with the injected scheduler.

### Non-goals
File Tray (the reference app has not shipped it either), BetterDisplay/DDC external-display brightness, keyboard backlight
HUD, 3D AirPods videos (needs assets we don't own; SF Symbols are used, with a subtle animated presentation),
WeatherKit (needs a paid entitlement; Open-Meteo instead), localization, licensing, updates.

## 2. Approaches considered

| Approach | Trade-off | Verdict |
|---|---|---|
| **A. Grow the existing engine** (`NotchEngine` learns a set of live activities, an expanded activity and dismissal) and add one manager per feature, as M1/M2 did | Keeps one tested state machine; changes are additive | **Chosen** |
| B. Replace the engine with a per-display controller like the reference app's 100-property `NotchController` | Closer to the original, but throws away the tested engine and duplicates state per display | Rejected |
| C. Plugin-style "activity providers" with a registry | Elegant, but more abstraction than eight known features need | Rejected |

## 3. Engine changes (EeeilandCore)

```swift
enum LiveActivity { case none, playing, calendar, locked }
enum QuickPeek    { case none, playing, calendar }
enum ExpandedActivity { case home, nowPlaying, calendar }
enum IdleActivity { case mostRecent, playing, calendar }     // which live activity wins when several are active
struct NotchPresentation { var content: NotchContent; var isExpanded: Bool; var expanded: ExpandedActivity }
```

- `setActivity(_ activity, active: Bool)`: a set of active activities. `setLiveActivity(.playing/.none)` stays
  as the M1 shorthand for the `.playing` member.
- **Choice:** `.locked` always wins. Otherwise `IdleActivity`: `.playing`/`.calendar` prefer that one when
  active; `.mostRecent` picks the most recently activated.
- **Dismiss:** swipe up on a collapsed live activity (setting `swipeToDismiss`, default on) hides it until it is
  deactivated and activated again (e.g. a new event or media starting after idle). Dismissed activities don't
  count for the choice.
- **Cycle:** swipe down while expanded cycles the expanded activity through those available
  (home → nowPlaying → calendar). Swipe down while collapsed still expands.
- **Expansion from idle:** with `expandIdle` (default on), hover/tap on idle content expands to `.home`.
  Expanding live media opens `.nowPlaying`; expanding a calendar activity opens `.calendar`.
- **Gesture settings:** `swipeToSkip` (left/right), `swipeToDismiss`, `naturalSwipe` handled at input level.
- `NotificationKind` gains `focus(FocusMode, on: Bool)`, `timeToLeave(title: String, minutes: Int)`,
  `deviceLowBattery(BluetoothDevice)`, `unlocked`, `keepAwake(Bool)`.
- `NotchLayout.shapeSize` gets sizes per expanded activity: home/calendar 560×190, nowPlaying 520×180.

## 4. Features

### 4.1 Focus (M3)
- **Detection:** `FocusMonitor` (System) streams `/usr/bin/log stream --style ndjson --level info --predicate
  'subsystem == "com.apple.donotdisturb"'` in a child process and feeds each `eventMessage` to
  `FocusLogParser` (Core, tested), which recognizes mode identifiers (`com.apple.donotdisturb.mode.default`,
  `…sleep`, `…driving`, `…workout`, `…mindfulness`, `…reading`, `…personal`, `…work`, `…gaming`,
  `…reduce-interruptions`) and on/off transitions. Initial state read from
  `~/Library/DoNotDisturb/DB/Assertions.json` + `ModeConfigurations.json` when readable (Full Disk Access).
- **Escape hatch:** `eeeiland://focus?on=1&name=Work` deep link (Shortcuts automation), documented in the
  manual checklist.
- **UI:** notification `focus(mode, on)` (glyph + mode name / "Off"), 2.5 s. Optional sound on Sleep focus.
  Optional "show Focus glyph instead of waveform" while a focus is on.

### 4.2 Calendar (M3)
- EventKit full access; fetch today + tomorrow on start, `EKEventStoreChanged`, wake, day change, and every
  5 min. Per-calendar exclusion (`excludedCalendarIDs`).
- `CalendarEvent` model (Core). `MeetingLinkDetector` (Core, tested): Zoom, Google Meet, Teams, Webex, FaceTime
  links in URL/location/notes.
- `CalendarPolicy` (Core, tested): activity is active from `eventLeadMinutes` (default 10) before start until
  start (or until end with `activityDuringEvents`); label "in 8 min" / "now"; quick peek when the activity
  starts; next wake-up time so the manager schedules exactly.
- **Time to leave:** for events with a location, CoreLocation + `MKDirections` ETA (drive/walk/transit setting)
  checked 60 min ahead; notification `timeToLeave` when `start - eta - buffer <= now`, once per event.
- Hourly chime (optional sound on the hour).
- **Views:** compact = calendar-color dot + title left, "in 8 min" right; expanded `.calendar` = list of the next
  events today with times, colors, Join buttons; `.home` = date + mini month strip + next 3 events + weather.
- Open in Calendar / Fantastical / Notion Calendar (setting).

### 4.3 Weather (M3)
- Open-Meteo `api.open-meteo.com/v1/forecast` (no key) with current temperature, weather code, is_day, daily
  max/min, sunrise/sunset. Location from CoreLocation; when not authorized, a city typed in settings resolved
  via Open-Meteo geocoding. Cached 30 min in `UserDefaults`. `WeatherCode` (Core, tested) maps WMO codes to SF
  Symbols and text. Units: auto (locale), °C, °F.

### 4.4 Lock screen (M4)
- `LockMonitor` (System): `com.apple.screenIsLocked/Unlocked`, `com.apple.screensaver.didstart/didstop`.
- While locked: activity `.locked` (lock glyph). On unlock: notification `.unlocked` (open lock, 1.2 s).
- **Lock-screen widgets:** `LockSpace` (System) resolves SkyLight `SLSMainConnectionID`, `SLSSpaceCreate`,
  `SLSSpaceSetAbsoluteLevel`, `SLSShowSpaces`, `SLSSpaceAddWindowsAndRemoveFromSpaces`; a borderless window with
  the widgets (clock-adjacent card: now playing with controls, battery, connected devices, focus, next event,
  weather; each toggleable) is moved into that space while locked. Missing symbols → feature off, shown in
  Diagnostics. The notch panels join the space too so the `.locked` activity shows on the lock screen.
- Lock/unlock sounds (system sounds), optional.
- **Keep awake:** `IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep)` toggled from the status
  menu, settings and `eeeiland://keep-awake`; notification `keepAwake(on)`.

### 4.5 Now Playing gaps
- Extra controls via AppleScript for Music/Spotify: like/favorite (Music), shuffle, repeat, copy link (Spotify
  share URL), in a row under the scrubber (settings: which controls).
- Tap artwork → activate the source app. "Hide while source app is frontmost" setting.
- Color style: artwork-tinted bars and gradient backdrop in the expanded player (`colored`, `mono`).
- Artwork flip (3D rotation) on track change (setting to disable). Peek on change toggle, idle hide duration.

### 4.6 HUD gaps
- Progress style `white | accent | tinted` (tinted = volume blue/brightness yellow), show percentage, output
  device glyph (headphones/AirPods/speaker by the default output's transport + name), HUD duration setting,
  volume feedback sound honoring `com.apple.sound.beep.feedback`.

### 4.7 Devices gaps
- Low battery warning for AirPods/headsets when any bud/single battery crosses below 20 % while connected (polled
  every 60 s for connected audio devices), optional sound.

### 4.8 Display and behavior
- Hide in fullscreen (frontmost app's window covers the screen), hide while gaming (frontmost app's
  `LSApplicationCategoryType` contains `games`), hide from capture (exists). `HideRules` in Core (tested).
- Force simulated notch, notch width/height offsets for the pill.
- Haptic feedback on expand and swipe (`NSHapticFeedbackManager`, setting).
- Contrast outline (thin white stroke at 12 % opacity), shadow when expanded, Liquid Glass background for the
  expanded view on macOS 26+ (`.glassEffect`) as a style option (`black` default, `glass`).
- Hide menu bar icon (re-open settings by launching the app again: `applicationShouldHandleReopen`).

### 4.9 Settings and onboarding (M5)
- Settings window: sidebar tabs General, Display, Gestures, HUD, Battery, Connectivity, Focus, Now Playing,
  Calendar & Weather, Lock Screen, Sounds, About (version, Diagnostics button, "Reset Onboarding").
- Onboarding on first launch (`hasCompletedOnboarding`): Welcome → Accessibility (animated fake HUD demo) →
  Media (Automation) → Bluetooth → Calendar → Location → Done. Each page has Grant / Skip and live status.

### 4.10 Deep links
`eeeiland://settings`, `eeeiland://diagnostics`, `eeeiland://keep-awake?on=0|1`, `eeeiland://focus?on=…&name=…`.
`CFBundleURLTypes` in `App-Info.plist`; `DeepLink.parse` in Core (tested).

## 5. Settings model
`Settings` grows to cover every option above. Loading keeps the M1 per-key `UserDefaults` layout, with
clamping and enum fallback for invalid values; new keys default as stated.

## 6. Testing
- **Unit:** engine (activity choice, dismissal, cycling, idle expansion, new notifications), calendar policy,
  meeting links, focus log parsing, weather parsing and codes, hide rules, deep links, settings round-trip,
  AirPods low battery policy.
- **Manual:** `docs/testing/m3-m5-manual.md`.
