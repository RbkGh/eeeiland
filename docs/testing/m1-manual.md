# Eeeiland M1 manual test checklist

Automated gate (run first):

    scripts/test.sh && scripts/build.sh && codesign --verify --strict build/Eeeiland.app

Use `scripts/test.sh`, never plain `swift test` (plain runs 0 Swift Testing tests under Command Line Tools).
Build output: `build/Eeeiland.app` (ad-hoc signed). Live log:

    /usr/bin/log stream --predicate 'subsystem == "com.eeeiland.app"'

(In zsh use `/usr/bin/log`; the bare `log` is a shell builtin.)

## 1. Launch / agent (spec criterion 1)
- [ ] `open build/Eeeiland.app`: no Dock icon, no app switcher entry.
- [ ] Notch-shaped overlay is visible on the selected display(s).
- [ ] Clicks beside the notch shape pass through to windows underneath.
- [ ] Status menu shows Settings…, Diagnostics…, Debug ▸, Quit; Quit exits the process.

## 2. Notch interaction and timing
- [ ] Hover expands after ~0.3 s; leaving collapses after ~0.2 s.
- [ ] First click on the collapsed notch expands it (no needed focus click).
- [ ] Expand/collapse uses the spring animation (response 0.4, damping 0.8), no flicker.
- [ ] With a track showing (collapsed or expanded): swipe left → next track, swipe right → previous track.

## 3. HUD (criterion 2)
- [ ] With Accessibility granted: volume up/down show the Eeeiland HUD; system OSD does not appear.
- [ ] Mute key shows the muted glyph; unmute restores level.
- [ ] Brightness up/down show the HUD with sun glyph and change brightness.
- [ ] Holding ⌥⇧ with volume/brightness keys moves in fine steps (fine step 1/64 instead of 1/16).
- [ ] HUD disappears after ~1.5 s and the previous activity is restored.
- [ ] Without Accessibility (revoke it): no tap installed, system OSD appears as usual, Diagnostics shows the "Accessibility" row as "Not granted" and the "Event tap" row as "Not installed; media keys use the system HUD", each with an "Open Settings…" button.
- [ ] Debug ▸ Fake volume and Fake brightness show the HUD.

## 4. Now Playing (criterion 3)
- [ ] Music: playing shows compact artwork + waveform; hover expands with title, artist, scrubber, controls.
- [ ] Spotify: same as Music.
- [ ] Safari YouTube: same (via MediaRemote helper).
- [ ] Play/pause, next, previous buttons act on the correct app (routed by track source).
- [ ] Scrubber drag seeks playback.
- [ ] Song change triggers a ~2 s quick peek.
- [ ] After pause the live activity stays ~5 s, then hides.
- [ ] Live stream (duration 0): scrubber is hidden, no crash.
- [ ] Debug ▸ Fake track shows a track.
- [ ] Helper connected: Diagnostics "MediaRemote helper" row shows "Connected" and the log shows `MediaManager ... helper connected`.
- [ ] AppleScript fallback: if the helper is unavailable/no info for 3 s (macOS 15.4+ restricts MediaRemote), Diagnostics "AppleScript fallback" row shows "Active (uses Automation for Music and Spotify)" (otherwise "Not in use"), the "MediaRemote helper" row shows "Not connected", and Music/Spotify polling (~1 s) works.
- [ ] Automation revoked: no crash; error logged; Diagnostics "Automation" row shows "Denied" for that app with an "Open Settings…" button.

## 5. Battery (criterion 4)
- [ ] Plug in power: charging notification (~2.5 s). Unplug: no notification (state only updates).
- [ ] Battery crossing below threshold (default 20%) while unplugged: low battery notification, once per discharge cycle.
- [ ] Toggle Low Power Mode on: low power notification.
- [ ] Debug ▸ Fake charging and Fake low battery show notifications.
- [ ] Desktop Mac without battery: feature disabled, no notifications, no errors.

## 6. Displays
- [ ] Display choice Built-in: overlay only on the built-in display.
- [ ] Display choice Main: overlay on the main display.
- [ ] Display choice All: overlay on every display.
- [ ] Clamshell (lid closed, external only): overlay falls back sensibly, no crash.
- [ ] Hot-plug an external display: overlay appears/disappears per the choice.

## 7. Settings (apply live)
- [ ] Enable HUD toggle takes effect immediately.
- [ ] Enable Now Playing toggle takes effect immediately.
- [ ] Enable Battery toggle takes effect immediately.
- [ ] Hover delay change takes effect.
- [ ] Low battery threshold change takes effect.
- [ ] Display choice change takes effect.
- [ ] Hide from screen capture: overlay absent from screenshot/screen recording when on, present when off.
- [ ] Launch at login: enable, log out/in, app starts (ad-hoc signed; may require the app to be in /Applications).

## 8. Diagnostics and permissions (criterion 5)
- [ ] Diagnostics lists rows "Event tap", "Accessibility", "DisplayServices", "MediaRemote helper", "AppleScript fallback", "Automation".
- [ ] "Automation" row reads "Music: <state> · Spotify: <state>" with states "Granted", "Denied", "Not yet asked" or "Unknown (app not running)"; opening Diagnostics never shows a permission prompt. The row shows a warning and an "Open Settings…" button only when an app is "Denied".
- [ ] DisplayServices unavailable (brightness keys passed through, row shows "Unavailable; brightness keys are not replaced"): covered by code review only, not manually testable.
- [ ] Diagnostics refreshes when the window is reopened/focused and after permission changes.
- [ ] "Open Settings…" buttons (Event tap and Accessibility rows → Accessibility; Automation row → Automation) open the correct System Settings panes. The "AppleScript fallback" row is informational (no button).
- [ ] Revoke Accessibility while running: HUD degrades to the system OSD within ~2 s, no crash; Diagnostics "Event tap" shows "Not installed".
- [ ] Re-grant Accessibility while still running (no relaunch): within ~2 s the log shows `media key tap installed` and the Eeeiland HUD replaces the system OSD again.
- [ ] After rebuilding, Accessibility must be re-granted (expected with ad-hoc signing; not a bug).

## 9. Build and tests (criterion 6)
- [ ] `scripts/test.sh` passes.
- [ ] `scripts/build.sh` produces `build/Eeeiland.app`.
- [ ] `codesign --verify --strict build/Eeeiland.app` succeeds.
- [ ] `grep -riE "licen[cs]e|trial|telemetry|sparkle" Sources BundleSupport scripts` prints nothing.

Record any failing item as a follow-up issue; do not mark M1 done with failures.
