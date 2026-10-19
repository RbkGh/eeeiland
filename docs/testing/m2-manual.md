# Eeeiland M2 manual test checklist

Automated gate (run first):

    scripts/test.sh && scripts/build.sh && codesign --verify --strict build/Eeeiland.app

Build output: `build/Eeeiland.app`. Live log: `/usr/bin/log stream --predicate 'subsystem == "com.eeeiland.app"'`
Debug items live in the status menu under Debug ▸ ("Fake AirPods connected", "Fake AirPods disconnected").

## 1. Live waveform (Music, Spotify, Safari YouTube)
- [ ] Settings ▸ Features: "Live waveform" is on. Play a track in Music: the first start shows the system audio consent prompt.
- [ ] After consent, the four bars follow the music (bass moves the left bar, treble the right).
- [ ] Repeat with Spotify and with a YouTube video in Safari.
- [ ] The M1 simulated bars and the live bars both animate. To tell them apart, toggle "Live waveform" off and on while music plays: off = simulated motion, on = motion that follows the audio.
- [ ] Pause for a second or two and resume: bars do not restart or hiccup (2 s grace). A HUD covering the activity does not stop capture either.
- [ ] Pause for longer than the grace period: capture stops; Diagnostics "Audio capture" shows "Not running (starts while media plays)".
- [ ] Silence while "playing" (mute a tab, gap between tracks): bars sit at the minimum height, nothing glitches.

## 2. Capture consent and denial
- [ ] Denial cannot be detected: the tap starts and delivers silence. If the bars stay flat while music plays, grant access in System Settings ▸ Privacy & Security ▸ Screen & System Audio Recording ▸ "System Audio Recording Only" (enable Eeeiland), then restart Eeeiland.
- [ ] Diagnostics "Audio capture" says "Running (tap active)" while capturing; this only means the tap is up, not that audio is arriving.
- [ ] If the tap fails to start, the row shows "Failed (OSStatus n)" with an "Open Settings…" button that opens the privacy pane; the app keeps working and bars fall back to the simulated animation.

## 3. Output device changes while capturing
- [ ] While music plays and bars are live, plug in wired headphones: bars may freeze briefly but resume following the audio.
- [ ] Connect AirPods (output switches): same, bars resume; no crash.
- [ ] Switch back to the built-in speakers: same.

## 4. AirPods and other Bluetooth devices
- [ ] First launch triggers the Bluetooth permission prompt; allow it. Diagnostics "Bluetooth" shows "Allowed".
- [ ] Connect AirPods: a notification shows the device name and battery (for AirPods, case/left/right as available), for about 3 s.
- [ ] Disconnect AirPods: a "disconnected" notification shows for about 2 s.
- [ ] Headphones whose battery never appears (third-party headset): the notification still shows after about 2 s, with "Connected".
- [ ] A Bluetooth keyboard and a mouse: connecting shows a notification with an appropriate icon, with battery when reported.
- [ ] Flapping: connect/disconnect the same device quickly several times; notifications are suppressed rather than spammed (3 s hold).
- [ ] Devices already connected at launch (quit, start Eeeiland with AirPods connected): no notification at launch.
- [ ] Debug ▸ "Fake AirPods connected" and "Fake AirPods disconnected" show the notifications.
- [ ] Deny Bluetooth in System Settings: Diagnostics "Bluetooth" shows "Denied" with "Open Settings…"; the app does not crash. "Not determined" before the prompt is shown as OK.

## 5. Settings toggles apply live
- [ ] Settings ▸ Features ▸ "Device notifications" off: connecting a device shows nothing; on again: notifications return, without restart.
- [ ] "Live waveform" off while music plays: bars become simulated and capture stops (Diagnostics "Audio capture" ▸ "Not running ..."); on again: capture resumes.

## 6. Diagnostics rows
- [ ] Diagnostics… lists "Audio capture" and "Bluetooth" below "Automation" and they refresh every 2 s while the window is open.
- [ ] "Audio capture": "Running (tap active)" / "Failed (OSStatus n)" / "Not running (starts while media plays)".
- [ ] "Bluetooth": "Allowed" / "Denied" / "Restricted" / "Not determined".

## 7. Regression
- [ ] All M1 checks in `docs/testing/m1-manual.md` still pass.
