<p align="center"><img src="marketing/icon/icon-1024.png" width="160" alt="Eeeiland icon"></p>

<h1 align="center">Eeeiland</h1>
<p align="center"><b>The Dynamic Island for your Mac's notch.</b><br>Free · open source · no account · no subscription</p>

> *"Eeei!"*: what people in Ghana say when something surprises them. That's the face your notch makes now.

Eeeiland turns the MacBook notch into a living island: your music with a live waveform, AirPods battery,
volume and brightness, your next meeting with a Join button, time to leave, Focus, weather and lock-screen
widgets, all growing out of the notch with smooth Dynamic Island animations.

## Download

Get the latest **`Eeeiland-x.y.z.dmg.zip`** from [Releases](../../releases), unzip it, open the DMG and drag
**Eeeiland** to **Applications**.

**Requirements:** macOS 15 Sequoia or later on an Apple silicon Mac. Every MacBook with a notch works; other Macs get a
simulated notch.

### First launch (important)

Eeeiland is not notarized by Apple (it's a free open-source project without a paid developer account), so macOS will
block it the first time:

1. Open Eeeiland from Applications. When macOS says it can't verify the app, click **Done**.
2. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to Eeeiland, then confirm.

Or, in Terminal: `xattr -dr com.apple.quarantine /Applications/Eeeiland.app`

The first-launch tour then walks you through the permissions. Each one is optional and only turns on its own feature:

| Permission | Used for |
|---|---|
| Accessibility | Replacing the volume and brightness pop-ups |
| Automation (Music, Spotify) | Shuffle, repeat, favorite and the fallback Now Playing source |
| System Audio Recording | The live waveform (audio is analyzed in memory, never recorded or sent anywhere) |
| Bluetooth | AirPods and device battery |
| Calendars | Upcoming events and meeting links |
| Location | Local weather and time to leave |

After every update macOS may ask for Accessibility again, because the app is ad-hoc signed.

## Features

**The notch comes alive**
- Live activities, notifications and quick peeks that grow out of the MacBook notch, with Dynamic Island–style spring animations
- Hover (or click) to expand; hovering an idle notch opens a **home view** with the date, your next events and the weather
- Several activities at once (music, upcoming event, lock screen): the notch shows the most recent one, or the one you prefer
- Trackpad gestures: swipe left/right to skip tracks, swipe up to dismiss an activity, swipe down to expand and cycle views
- Works on displays without a notch too (a simulated pill you can resize), on the built-in, main or all displays
- Hides automatically in fullscreen apps and while gaming; optional hide from screen recordings
- Haptic feedback, contrast outline and an optional Liquid Glass look on macOS 26

**Now Playing**
- Music, Spotify, browsers and anything that reports to macOS Now Playing
- Compact artwork + **live audio waveform** that follows what you hear
- Expanded player: artwork (with a flip on track change), scrolling title, scrubber, play/pause/skip
- Shuffle, repeat, favorite (Music) and copy link (Spotify); click the artwork to open the source app
- Colored or mono styles, peek on song change, optional hide while the music app is in front

**Volume & brightness**
- Replaces the system volume and brightness pop-ups with a notch HUD
- White, accent or tinted styles, optional percentage, ⌥⇧ fine steps
- Volume glyph matches your output device (AirPods, headphones, speakers, display)

**AirPods & Bluetooth**
- Connect / disconnect notifications with left, right and single battery levels
- Low battery warning for headphones, with an optional sound

**Battery**
- Charging, low battery and Low Power Mode notifications, configurable threshold and sounds

**Calendar**
- Upcoming-event countdown in the notch and a quick peek before it starts
- One-click **Join** for Zoom, Google Meet, Teams, Webex and FaceTime links
- **Time to leave** alerts using travel time by car, on foot or by transit
- Optional hourly chime; open events in Calendar, Fantastical or Notion Calendar

**Weather**
- Current conditions, high/low and sunrise/sunset from Open-Meteo (no account), by location or by city

**Focus**
- Notifications when a Focus mode turns on or off (Do Not Disturb, Work, Sleep and more)
- `eeeiland://focus` deep link for Shortcuts automations

**Lock screen**
- Lock icon in the notch while locked and an "Unlocked" animation
- Lock-screen widgets: now playing with controls, battery, devices, Focus, next event and weather
- Lock and unlock sounds, and **Keep Awake** from the menu bar

**Everything else**
- A full settings window with 12 sections and live previews
- First-launch tour that walks through every permission with live demos
- `eeeiland://` deep links (settings, diagnostics, keep-awake, focus, expand)
- Diagnostics window that explains any missing permission
- Free and open source. No account, no subscription, no telemetry

## Privacy

Eeeiland has no account, analytics or telemetry. The only network requests go to
[Open-Meteo](https://open-meteo.com) for weather (and to Apple Maps for travel time when you use time to leave).

## Build from source

Requires Xcode 16+ (or Swift 6 Command Line Tools) on macOS 15+.

```sh
scripts/test.sh                 # unit tests
scripts/build.sh                # ad-hoc signed build/Eeeiland.app
scripts/package.sh              # build/Eeeiland-<version>.dmg and .dmg.zip
```

The design docs live in [`docs/superpowers/specs`](docs/superpowers/specs) and manual test checklists in
[`docs/testing`](docs/testing).

## How it works (and caveats)

Some features rely on private macOS interfaces, always loaded at runtime with a fallback: MediaRemote for system-wide
Now Playing (through a small XPC helper), DisplayServices for brightness, and SkyLight for lock-screen widgets. Focus
detection reads the system log. Apple can change any of these in an OS update; when one stops working the feature
turns itself off and the Diagnostics window says why.

## License

[MIT](LICENSE)
