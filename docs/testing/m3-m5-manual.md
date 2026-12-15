# Eeeiland M3–M5 manual test checklist

Automated gate (run first):

    scripts/test.sh && scripts/build.sh && codesign --verify --strict build/Eeeiland.app

Use `scripts/test.sh`, never plain `swift test`. Build output: `build/Eeeiland.app`. Live log:

    /usr/bin/log stream --predicate 'subsystem == "com.eeeiland.app"'

Debug items live in the status menu under Debug ▸ ("Fake upcoming event", "Fake time to leave", "Fake Focus",
"Fake lock", plus the M1/M2 ones). Deep links can be fired from Terminal with `open 'eeeiland://…'`.
To replay first launch: `defaults delete com.eeeiland.app hasCompletedOnboarding` (or Settings ▸ About ▸
Reset Onboarding), and `tccutil reset All com.eeeiland.app` to clear granted permissions.

## 1. Engine: several live activities, idle expansion, dismiss and cycle (spec §3)
- [ ] Idle notch (nothing playing, no event): hover expands to Home (date, mini month strip, next events, weather). Settings ▸ General ▸ "Expand the idle notch to Home" off: hovering an idle notch does nothing.
- [ ] Play music, then Debug ▸ "Fake upcoming event": with "Preferred activity" = Most recent the calendar activity shows; = Now Playing the media activity shows; = Calendar the calendar activity shows.
- [ ] Expanding live media opens Now Playing; expanding the calendar activity opens Calendar.
- [ ] Expanded: swipe down cycles Home → Now Playing → Calendar → Home (only the views available right now).
- [ ] Collapsed live activity: swipe up dismisses it; the next activity (or idle) shows. It comes back only when it deactivates and starts again (e.g. a new event, media after idle).
- [ ] Status menu ▸ "Restore Dismissed Activities" brings dismissed activities back immediately.
- [ ] Settings ▸ Gestures ▸ "Swipe up to dismiss" off: swipe up does nothing. "Swipe left or right to skip" off: horizontal swipes don't skip.
- [ ] Haptic feedback on expand and on swipes (Force Touch trackpad); off with General ▸ "Haptic feedback".
- [ ] Debug ▸ "Fake lock": `.locked` wins over every other activity.

## 2. Focus (spec §4.1)
- [ ] Turn on Do Not Disturb from Control Center: a notification with the moon glyph and "Do Not Disturb" shows for ~2.5 s. Turn it off: notification with "Off".
- [ ] Repeat with Sleep, Work and a custom Focus (generic glyph, its name).
- [ ] Sleep Focus with Settings ▸ Focus ▸ "Sound when Sleep Focus turns on" on: a sound plays; off: silent.
- [ ] "Show the Focus symbol instead of the waveform" on, music playing, Focus on: the compact activity shows the Focus glyph instead of the bars.
- [ ] Diagnostics ▸ "Focus detection" shows "Monitoring · …"; without Full Disk Access the detail says the initial state needs it and offers "Open Settings…" (opens Privacy ▸ Full Disk Access).
- [ ] With Full Disk Access granted, quit and relaunch with a Focus on: the row says "initial state readable" and the Focus is known at launch.
- [ ] `open 'eeeiland://focus?on=1&name=Work'` shows the Work notification; `open 'eeeiland://focus?on=0'` shows "Off".
- [ ] Settings ▸ Focus ▸ "Copy" copies `eeeiland://focus?on=1&name=Work`; a Shortcuts personal automation ("When Work turns on" → Open URLs) with it works.
- [ ] Settings ▸ Focus ▸ "Focus notifications" off: no notifications.

## 3. Calendar (spec §4.2)
- [ ] Settings ▸ Calendar & Weather: "Calendar access" shows "Not set up" with "Allow…"; pressing it shows the system prompt. After allowing, the badge turns green ("Allowed") without reopening the window.
- [ ] Denied: badge red, "Open System Settings…" opens Privacy ▸ Calendars. Diagnostics ▸ "Calendar" shows "Denied" with "Open Settings…".
- [ ] "Show events from": one toggle per calendar with its color; turning one off hides its events in the notch and Home view (the ID lands in `excludedCalendarIDs`); on again restores them.
- [ ] Create an event starting in 9 min: the calendar activity (color dot + title, "in 8 min") appears 10 min before (the "Show events" lead time); it changes to "now" at the start and goes away at the start (or at the end with "Keep showing during the event").
- [ ] A quick peek shows when the activity starts. Event sound plays if Sounds ▸ "Upcoming event" is on.
- [ ] An event with a Zoom/Meet/Teams/Webex/FaceTime link shows a Join button in the expanded Calendar view; it opens the meeting.
- [ ] Clicking an event opens it in the app chosen in "Open events in" (Calendar / Fantastical / Notion Calendar).
- [ ] Editing an event in Calendar updates the notch within seconds (`EKEventStoreChanged`); after wake and at midnight the list refreshes.
- [ ] Time to leave: an event with a location ~30 min away by car, starting soon: the "time to leave" notification appears when start − ETA − extra time ≤ now, once per event. Travel mode and "Extra time" change the timing. Debug ▸ "Fake time to leave" shows it.
- [ ] Sounds ▸ "Hourly chime" on: a chime on the hour.
- [ ] Settings ▸ "Calendar" off: no calendar activity, no Home events.

## 4. Weather (spec §4.3)
- [ ] Settings ▸ Calendar & Weather ▸ "Location access": "Allow…" shows the prompt; after allowing, the badge turns green; Diagnostics ▸ "Location" shows "Allowed".
- [ ] Home view shows the current temperature, condition symbol and high/low for your location.
- [ ] Deny location, type a city (e.g. "Berlin") and press Return: the weather switches to that city. The setting is saved only on Return or when the field loses focus.
- [ ] Temperature: Automatic follows the region; °C and °F force the unit.
- [ ] Offline relaunch: the cached weather (≤ 30 min old) still shows.
- [ ] "Weather" off: no weather on Home or the lock screen.

## 5. Lock screen and keep awake (spec §4.4)
- [ ] Lock the Mac (Ctrl-Cmd-Q): the notch shows a lock glyph on the lock screen. Unlock: an open-lock animation for ~1.2 s.
- [ ] Settings ▸ Lock Screen ▸ "Lock and unlock sounds" on: sounds on lock and unlock.
- [ ] Widgets on: a card under the clock with Now Playing (with controls), battery, connected devices, Focus, next event, weather; each per-widget toggle removes its widget. "Widgets" off removes the card.
- [ ] Diagnostics ▸ "Lock-screen space" says "Available"; if "Unavailable", widgets stay off and Settings ▸ Lock Screen says so.
- [ ] Status menu ▸ "Keep Awake": checkmark on; a keep-awake notification shows; `pmset -g assertions` lists `PreventUserIdleDisplaySleep` for Eeeiland. Uncheck: assertion gone.
- [ ] Settings ▸ Lock Screen ▸ "Keep awake" mirrors the menu state both ways; Diagnostics ▸ "Keep awake" says "On; the display will not sleep" / "Off".
- [ ] `open 'eeeiland://keep-awake?on=1'`, `?on=0`, `?on=toggle` and plain `eeeiland://keep-awake` (toggle) work.

## 6. Now Playing gaps (spec §4.5)
- [ ] Extra controls (Settings ▸ Now Playing ▸ "Extra controls"): Music shows favorite, shuffle, repeat; Spotify shows shuffle, repeat, copy link (the share URL lands on the clipboard).
- [ ] Clicking the artwork brings the source app to the front.
- [ ] "Hide while the playing app is in front": with Music frontmost the media activity hides; switch away and it returns.
- [ ] Colors: Artwork tints the bars and the expanded backdrop; Monochrome uses white.
- [ ] "Flip artwork on track change": the artwork rotates on skip; off: crossfade only.
- [ ] "Peek when the track changes" off: no peek on skip. "Hide after pausing" changes how long a paused track stays.

## 7. HUD gaps (spec §4.6)
- [ ] Settings ▸ HUD preview reflects every option live (bar color, percentage, output device glyph).
- [ ] Progress bar White / Accent / Tinted (volume blue, brightness yellow) on the real HUD.
- [ ] "Show percentage" shows the number next to the bar.
- [ ] "Show output device": AirPods connected → AirPods glyph; wired headphones → headphones; built-in → speaker.
- [ ] "Duration" changes how long the HUD stays.
- [ ] Volume feedback sound plays on volume change when System Settings ▸ Sound ▸ "Play feedback when volume is changed" is on and the Eeeiland toggle is on.

## 8. Devices gaps (spec §4.7)
- [ ] AirPods connected with a bud dropping below 20 %: a low-battery notification (once per crossing), with sound when Connectivity ▸ "Low battery sound" is on.
- [ ] Connectivity ▸ "Bluetooth" row shows the permission live; "Allow…" shows the prompt when not determined; denied → "Open System Settings…".

## 9. Display and behavior (spec §4.8)
- [ ] Fullscreen app (e.g. Safari fullscreen) with "Hide in fullscreen" on: notch content hides; leaving fullscreen brings it back.
- [ ] A game (App Store category Games) frontmost with "Hide while gaming" on: hides.
- [ ] "Force simulated notch" on a notched Mac: the pill replaces the real notch shape. Width/Height sliders resize it live; the preview in Settings matches; "Reset Size" restores the default.
- [ ] "Contrast outline": thin light outline around the notch (and in the Settings preview).
- [ ] "Expanded background" Glass on macOS 26: frosted glass expanded view; Black: solid black. On macOS 15 Glass falls back to black.
- [ ] "Hide from screen capture": a screenshot (Cmd-Shift-3) doesn't show the notch content.
- [ ] "Hide menu bar icon" on: the status item disappears immediately; off: it comes back immediately.
- [ ] With the icon hidden, open `build/Eeeiland.app` again (Finder/Spotlight): the Settings window opens (the reopen handler), without starting a second instance.

## 10. Settings window (spec §4.9)
- [ ] Status menu ▸ "Settings…" (or Cmd-, with the menu open) opens a ~720×520 window with a sidebar: General, Display, Gestures | HUD, Battery, Connectivity, Focus, Now Playing, Calendar & Weather, Lock Screen | Sounds, About, each with a colored SF Symbol tile.
- [ ] Every pane is a grouped form with section headers and grey footnotes; controls are right-aligned consistently; nothing is clipped at the minimum size.
- [ ] Every toggle/picker/slider changes the behavior live, without restart, and survives a relaunch.
- [ ] Dependent controls dim when their master switch is off (e.g. HUD style when the HUD is off, per-widget toggles when widgets are off, every sound when "Play sounds" is off).
- [ ] Sounds: each ▶︎ button previews its sound.
- [ ] About: version from the bundle ("Version 0.1.0 (1)"; "Development build" when run with `swift run`), "Open Diagnostics…" opens Diagnostics.
- [ ] About ▸ "Reset All Settings…" shows a confirmation sheet (not an alert). Cancel/Esc changes nothing; Reset restores every default (onboarding stays completed; launch at login turns off).
- [ ] The window remembers its position; reopening it while open just brings it to the front.

## 11. Onboarding (spec §4.9)
- [ ] First launch (no `hasCompletedOnboarding`): a 640×460 window with a transparent title bar opens: Welcome → Volume and brightness → Now Playing → AirPods and devices → Calendar → Weather and travel time → You're all set. Progress dots track the page.
- [ ] Welcome: the notch illustration morphs idle → compact (artwork + bars) → expanded player and loops.
- [ ] Accessibility page: the fake HUD level steps up and down with the keycaps "pressing". "Open Accessibility Settings" shows the system prompt and opens Privacy ▸ Accessibility; enabling Eeeiland there flips the status to "Accessibility is on" within ~1 s while the window stays open.
- [ ] Media page: with Music and Spotify open, "Allow Music and Spotify" shows the Automation prompt for each (the window stays responsive); badges then read "Allowed"/"Denied". A closed app reads "Not open". "Audio Recording Settings…" opens Privacy ▸ Screen & System Audio Recording.
- [ ] Bluetooth page: "Allow Bluetooth" shows the Bluetooth prompt; status updates live.
- [ ] Calendar and Location pages: the buttons show the system prompts; statuses update live; if denied, the button opens the matching privacy pane.
- [ ] Each permission page: Back, Skip (hidden once granted) and Continue work; Return = Continue, Esc = Skip.
- [ ] "Get Started" closes the window; relaunch: no onboarding. Closing the window early (red button) also marks onboarding as completed.
- [ ] Settings ▸ About ▸ "Reset Onboarding" and `open 'eeeiland://onboarding'` show the tour again from Welcome.
- [ ] Relaunching the app while onboarding is pending shows the tour, not Settings.

## 12. Deep links (spec §4.10)
- [ ] `open 'eeeiland://settings'` opens Settings; `eeeiland://settings/hud`, `/now-playing`, `/calendar`, `/lock-screen`, `/sounds`, `/about` select that tab (also when the window is already open).
- [ ] `open 'eeeiland://diagnostics'` opens Diagnostics.
- [ ] `open 'eeeiland://expand?view=home'` expands to Home; `view=nowPlaying` with music playing opens Now Playing; `view=calendar` with an upcoming event opens Calendar. A view that isn't available does nothing.
- [ ] Keep awake and Focus links: see §2 and §5.
- [ ] With Eeeiland not running, `open 'eeeiland://settings/battery'` launches it and opens the Battery tab.
- [ ] An unknown link (`eeeiland://nope`) does nothing and logs "Ignoring unknown URL".

## 13. Diagnostics
- [ ] Rows, refreshed every 2 s: Event tap, Accessibility, DisplayServices, MediaRemote helper, AppleScript fallback, Automation, Audio capture, Bluetooth, Calendar, Location, Focus detection, Lock-screen space, Keep awake.
- [ ] Calendar/Location: "Full access"/"Allowed" (OK), "Not determined" (OK, offers the pane), "Denied"/"Restricted" (not OK, "Open Settings…" opens Privacy ▸ Calendars / Location Services).

## 14. Regression
- [ ] All checks in `docs/testing/m1-manual.md` and `docs/testing/m2-manual.md` still pass (the M1/M2 "Settings ▸ Features" toggles now live in HUD, Now Playing, Battery and Connectivity).
