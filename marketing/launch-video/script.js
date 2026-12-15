// The narration, line by line. `say` is what the voice reads; [word](/phonemes/) pins a pronunciation.
// voiceover.py renders each line to vo/<id>.flac and writes the measured word timings to vo/vo.js;
// score.js then lays the whole edit out around those timings, so picture, captions and sound stay in sync.
var SCRIPT = {
  voice: 'af_heart',   // Kokoro-82M voice (Apache-2.0). Others worth a listen: af_bella, am_puck, am_fenrir, bm_george
  speed: 1.03,
  lines: [
    { id: 'hook1',  say: 'You paid for the notch.', speed: 0.97 },
    { id: 'hook2',  say: 'And it does... nothing.', speed: 0.95 },
    { id: 'hook3',  say: 'Until now.', speed: 0.9 },
    { id: 'meet',   say: 'Meet [Eeeiland](/ˈAlˌænd/).' },
    { id: 'tag',    say: 'The Dynamic Island for your Mac.' },
    { id: 'music',  say: 'Your music, live in the notch.' },
    { id: 'swipe',  say: 'Swipe to skip.' },
    { id: 'hud',    say: 'Volume. Brightness.' },
    { id: 'pods',   say: 'AirPods in? Battery, instantly.' },
    { id: 'meeting', say: 'Meeting in eight minutes? One click, and you\'re in.' },
    { id: 'rapid',  say: 'Time to leave. Focus. Charging. Unlocked.' },
    { id: 'home',   say: 'Hover, and there\'s your whole day.' },
    { id: 'ghana',  say: 'In Ghana, when something shocks you, you say:' },
    { id: 'face',   say: 'That\'s the face your notch makes now.' },
    { id: 'free',   say: '[Eeeiland](/ˈAlˌænd/) is free. Open source. No account.' },
    { id: 'bio',    say: 'Link in bio.' },
    { id: 'send',   say: 'Send this to a friend with a notch.' },
  ],
  // The crowd that shouts "Eeei!": every voice reads the carrier sentence, voiceover.py keeps only its last
  // word (a long "Ay!"), and build-audio.js layers the takes into one shout.
  shout: { carrier: 'And everybody shouts: [Eeei](/ˈA/)!', word: 'Eeei', speed: 0.75,
    voices: ['af_heart', 'af_bella', 'af_nova', 'af_sarah', 'af_jessica', 'af_kore', 'af_aoede', 'am_puck', 'am_fenrir', 'am_michael', 'am_eric', 'am_liam', 'am_onyx', 'bf_emma', 'bm_george', 'bm_fable'] },
};
if (typeof module !== 'undefined') module.exports = SCRIPT;
