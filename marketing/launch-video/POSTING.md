# Eeeiland launch video: posting kit

**File:** `eeeiland-launch.mp4` (40.5 s, 1080×1920, 60 fps, H.264 + AAC, about 14 MB). It has its own sound now:
a voiceover, an original score and sound design, mastered to −14 LUFS with a true peak of −1.8 dBTP, the usual
target for streaming and short-form video. Captions are burned in and timed to the voice word by word.

## Why it's built to travel
- **The hook lands in 1.3 s** ("You paid for the notch. And it does… nothing.") and calls out every MacBook owner,
  over dead clicks, cobwebs and a snoring notch.
- **The drop at 4.5 s:** "Until now." The beat drops on the exact frame the notch wakes up and the icon yells "EEEI!".
- **A feature every 1.5 to 3 s**, cut on the beat, each with its own click, whoosh or chime and a big caption, so it
  also works muted (most people watch with the sound off).
- **The "Eeei!" moment at 26.5 s:** "In Ghana, when something shocks you, you say…" and a crowd shouts it on the
  second drop. That is the line people quote in the comments.
- **The share prompt** ("Send this to a friend with a notch") targets shares and tags, the strongest reach signals.
- **The loop:** the last frame is the first frame, a plain dead notch, so replays blend in and count as rewatches.
- **Safe zones:** captions and the end card keep out of the top 150 px, the bottom 300 px and the right-hand
  140 px, where the apps draw their own buttons and captions.

## Timeline
| Time | What happens |
|---|---|
| 0.0 s | Hook on a grey, dead notch: "You paid for the notch. And it does… nothing." (two dead clicks, a thud) |
| 3.5 s | "Until now." The screen dims, a riser builds, the notch trembles |
| 4.5 s | **Drop.** The notch lights up, the wallpaper gets its colour, the face shouts "EEEI!" |
| 5.5 s | Title: "Meet Eeeiland. The Dynamic Island for your Mac." (wide shot of the MacBook) |
| 8.5 s | Music: an album flies into the notch, a click opens the player, a trackpad swipe skips the track |
| 12.5 s | Volume and brightness HUD, key by key |
| 14.5 s | AirPods connect: battery rings |
| 16.5 s | "Meeting in eight minutes? One click, and you're in." (Join click at 19.0 s) |
| 20.5 s | Rapid fire: Time to leave, Focus, Charging, Unlocked (one every 0.75 s) |
| 23.5 s | Hover: the home view with calendar, weather and what's next |
| 26.5 s | Zoom through the notch to the icon: "In Ghana, when something shocks you, you say…" |
| 28.5 s | **Second drop:** the crowd shouts "EEEI!", then "That's the face your notch makes now." |
| 31.0 s | End card: Free, Open source, No account, Download now (clicked at 35.0 s), URL, "link in bio" |
| 35.8 s | "Send this to a friend with a notch." Final hit at 38.5 s |
| 39.5 s | The icon's notch dives back into the MacBook's: the loop point |

## Audio
- **Everything is original and made in code.** The score (afro-house, D minor, 120 BPM) and every click, whoosh,
  riser and chime are synthesized by `build-audio.js`. No samples and no library music, so there is nothing to
  license or credit.
- **Adding a trending sound still works.** In the TikTok / Reels / Shorts editor, add the sound, keep the original
  audio at 100% and pull the added sound down to about 5 to 10%. The post is then listed under that sound and the
  voice stays clear.
- **The voice** is Kokoro-82M (voice `af_heart`), an open text-to-speech model under the Apache-2.0 licence, so the
  recording is free to use commercially. The Mac's own `say` voices were left out on purpose: the macOS licence
  allows them for personal, non-commercial use only.
- **It is a synthetic voice.** If a platform asks you to label AI-generated audio, switch that label on at upload.
- **The name is spoken "AY-land"**, like the "Eeei!" in it. If you say it differently, change the
  `[Eeeiland](/…/)` override in `script.js` and rebuild the voiceover, or record the lines yourself (see below).

## Voiceover script
> You paid for the notch. And it does… nothing. Until now.
>
> Meet Eeeiland. The Dynamic Island for your Mac.
>
> Your music, live in the notch. Swipe to skip. Volume. Brightness. AirPods in? Battery, instantly.
> Meeting in eight minutes? One click, and you're in. Time to leave. Focus. Charging. Unlocked.
> Hover, and there's your whole day.
>
> In Ghana, when something shocks you, you say: (crowd) "Eeei!" That's the face your notch makes now.
>
> Eeeiland is free. Open source. No account. Link in bio. Send this to a friend with a notch.

## Captions (pick one per platform)

**TikTok / Reels**
> your MacBook notch has been doing NOTHING this whole time 😳 Eeeiland turns it into a Dynamic Island: music,
> AirPods battery, meetings, weather & more. Free + open source. Link in bio 🔗 (sound on)
> #macbook #macbookpro #macbookair #macsetup #techtok #apple #dynamicisland #macos #opensource #productivity #desksetup

**TikTok / Reels, alternative that leans on the shout**
> In Ghana we say "Eeei!" when something shocks us. That's the face your MacBook notch makes now 😳
> Free + open source, link in bio 🔗
> #macbook #macsetup #techtok #dynamicisland #macos #opensource #ghana

**YouTube Shorts title**
> Your MacBook's notch is wasted… until now 😳 (free Dynamic Island for Mac)

**X / Threads**
> Your MacBook notch has been dead pixels this whole time.
>
> I made it a Dynamic Island 🏝️ Music + live waveform, AirPods battery, Join-meeting buttons, time to leave,
> Focus, lock-screen widgets.
>
> Free. Open source. No account.
> github.com/RbkGh/eeeiland

**Pinned comment**
> "Eeei!" is what we say in Ghana when something shocks you 🇬🇭 That's the face your notch makes now. Download:
> github.com/RbkGh/eeeiland (macOS 15+, Apple silicon)

## Posting tips
- Post natively on each platform (no watermarks from other apps).
- Put the GitHub link in your bio before posting: the video says "link in bio".
- Leave the platform's auto-captions off: the video has its own, and auto-captions cannot spell "Eeeiland".
- Cover frame: 5.0 s (the face and "EEEI!" over the lit notch) or 1.25 s ("YOU PAID FOR THE NOTCH.").
- Reply to early comments within the first hour; answer "does it work on X?" questions with a short screen recording.

## Rebuilding
The video is code: `renderAt(t)` in `video.html` draws any frame, and the soundtrack is synthesized from the same
timeline, so picture and sound cannot drift apart.

| File | What it is |
|---|---|
| `script.js` | The narration, line by line |
| `voiceover.py` | Renders the narration to `vo/*.flac` and measures word timings into `vo/vo.js` |
| `score.js` | The edit: every scene, caption, click and sound cue on one timeline, read by picture and sound |
| `build-audio.js`, `lib/dsp.js` | Synthesizes the score and effects, processes the voice, mixes and masters |
| `video.html` | The picture. Open it in a browser for a live preview (`?t=12.5` holds one moment) |
| `render.js` | Steps headless Chrome through every frame, then encodes and muxes with ffmpeg |

You need a Mac (the type is set in the system's Avenir Next and SF Pro), Node, ffmpeg (with libx264) on the PATH,
Google Chrome and `puppeteer-core`:

```sh
npm i puppeteer-core                          # anywhere; then PUPPETEER_PATH=<that folder>/node_modules/puppeteer-core
node render.js                                # soundtrack + 2430 frames + encode → eeeiland-launch.mp4, about a minute
node build-audio.js                           # the soundtrack alone → build/soundtrack.wav
node score.js                                 # print the timeline
node render.js sheet sheet.jpg 0 40.5 0.5     # contact sheet, to review an edit without rendering it
CRF=18 node render.js master.mp4              # a larger, sharper master to upload from (CRF 28 gives about 8 MB)
```

`build/` (frames and the soundtrack WAV) is git-ignored. The voice clips in `vo/` are committed, so the steps above
need no Python. Only when the script changes:

```sh
pip install "kokoro==0.9.4" soundfile         # Python 3.10 to 3.12; downloads the model (about 330 MB) on first run
python voiceover.py                           # every line and the crowd shout; or: python voiceover.py hook1 meet
node render.js
```

To use your own voice, record a line, save it over `vo/<id>.flac` and, in `vo/vo.js`, set that line's `dur` to the
new length and delete its `words` (or correct them, for the lines that are cut into several beats). Everything else
re-times itself around the new clip.
