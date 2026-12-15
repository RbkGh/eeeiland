// The edit decision list: one timeline for picture and sound. video.html (browser) and build-audio.js (Node)
// both load this file, so a caption, a click ripple and its click sound always come from the same number.
//
// Time has two clocks: seconds for the free-tempo hook, and beats after the drop (120 BPM, so a beat is exactly
// 30 frames at 60 fps). Narration is placed phrase by phrase: each phrase is a run of words cut out of a
// rendered line (see script.js / vo/vo.js) and anchored to a moment, so lines can be re-timed to the music.
(function (root) {
  'use strict';
  const node = typeof module !== 'undefined' && module.exports;
  const VO = node ? require('./vo/vo.js') : root.VO;

  const BPM = 120, BEAT = 60 / BPM;
  const T0 = 4.5;                       // the drop: the moment the notch comes alive (beat 0)
  const END = 72;                       // last beat
  const beat = b => T0 + b * BEAT;
  const DURATION = beat(END);           // 40.5 s
  const FPS = 60;

  // ------------------------------------------------------------------ narration
  // [id, line, first word, last word + 1, when, captions, options]
  //   when      seconds, or { b: beat }: the moment the anchor word (options.anchor, default 0) starts
  //   captions  ';' splits cards, '|' splits lines, '*' marks an emphasis word, '_' a dimmed one; one display
  //             word per spoken word ('~' joins two display words that are spoken as one)
  const EDIT = [
    ['hook1',    'hook1',   0, 5, 0.12,          'YOU PAID | FOR THE | *NOTCH.',             { style: 'hero' }],
    ['hook2a',   'hook2',   0, 3, 1.55,          'AND IT | DOES…',                           { style: 'hero' }],
    ['hook2b',   'hook2',   3, 4, 2.80,          '_NOTHING.',                                { style: 'hero' }],
    ['hook3',    'hook3',   0, 2, 3.50,          'UNTIL | *NOW.',                            { style: 'hero' }],
    ['meet',     'meet',    0, 2, { b: 2 },      'Meet *Eeeiland',                           { style: 'title' }],
    ['tag',      'tag',     0, 6, { b: 4 },      'The Dynamic Island for your Mac',          { style: 'title' }],
    ['music',    'music',   0, 6, { b: 8.1 },    'YOUR *MUSIC, ; LIVE IN | THE *NOTCH.'],
    ['swipe',    'swipe',   0, 3, { b: 13 },     'SWIPE | TO *SKIP.'],
    ['volume',   'hud',     0, 1, { b: 16.1 },   '*VOLUME.'],
    ['bright',   'hud',     1, 2, { b: 18 },     '*BRIGHTNESS.'],
    ['pods',     'pods',    0, 4, { b: 20.1 },   'AIRPODS IN? ; *BATTERY, | *INSTANTLY.'],
    ['meetingA', 'meeting', 0, 4, { b: 24.1 },   'MEETING IN | *EIGHT *MINUTES?'],
    ['meetingB', 'meeting', 4, 9, { b: 29 },     'ONE *CLICK, ; AND YOU\'RE *IN.',           { anchor: 1 }],
    ['leave',    'rapid',   0, 3, { b: 31.85 },  '*TIME *TO *LEAVE.'],
    ['focus',    'rapid',   3, 4, { b: 33.5 },   '*FOCUS.'],
    ['charging', 'rapid',   4, 5, { b: 35 },     '*CHARGING.'],
    ['unlocked', 'rapid',   5, 6, { b: 36.5 },   '*UNLOCKED.'],
    ['home',     'home',    0, 6, { b: 38.1 },   'HOVER, ; AND THERE\'S | YOUR *WHOLE *DAY.'],
    ['ghana',    'ghana',   0, 8, { b: 43.5 },   'IN *GHANA, ; WHEN SOMETHING | *SHOCKS YOU, ; YOU SAY:'],
    ['face',     'face',    0, 7, { b: 50 },     'THAT\'S THE *FACE ; YOUR *NOTCH | MAKES NOW.'],
    ['free',     'free',    0, 3, { b: 54 },     'Eeeiland is free',                         { style: 'end' }],
    ['open',     'free',    3, 5, { b: 56 },     'Open source',                              { style: 'end' }],
    ['account',  'free',    5, 7, { b: 58 },     'No account',                               { style: 'end' }],
    ['bio',      'bio',     0, 3, { b: 60 },     'Link in bio',                              { style: 'end' }],
    ['send',     'send',    0, 8, { b: 62.5 },   'Send this to a friend with a notch',       { style: 'end' }],
  ];

  function wordsOf(line) {
    const l = VO.lines[line];
    if (l.words && l.words.length) return l.words.map(([w, a, b]) => ({ w, a, b }));
    // no timings (a re-recorded line): spread the words over the clip by length
    const text = (root.SCRIPT || require('./script.js')).lines.find(x => x.id === line).say.replace(/\[([^\]]+)\]\([^)]*\)/g, '$1');
    const ws = text.split(/\s+/).filter(w => /[A-Za-z0-9]/.test(w)), total = ws.reduce((s, w) => s + w.length + 1, 0);
    let acc = 0;
    return ws.map(w => { const a = acc / total * l.dur; acc += w.length + 1; return { w, a, b: acc / total * l.dur }; });
  }

  const phrases = EDIT.map(([id, line, i0, i1, when, caption, opts = {}]) => {
    const all = wordsOf(line), dur = VO.lines[line].dur;
    const cutA = i0 === 0 ? 0 : (all[i0 - 1].b + all[i0].a) / 2;           // cut in the pause between words
    const cutB = i1 === all.length ? dur : (all[i1 - 1].b + all[i1].a) / 2;
    const at = typeof when === 'number' ? when : beat(when.b);
    const start = at - (all[i0 + (opts.anchor || 0)].a - cutA);            // when the cut clip starts playing
    const words = all.slice(i0, i1).map(w => ({ t0: start + w.a - cutA, t1: start + w.b - cutA }));
    // captions → cards → lines → words
    const cards = caption.split(';').map(c => c.trim().split('|').map(l => l.trim().split(/\s+/)));
    let k = 0;
    const cardObjs = cards.map(lines => ({
      lines: lines.map(ws => ws.map(raw => {
        const em = raw[0] === '*', dim = raw[0] === '_', text = raw.replace(/^[*_]/, '').replace(/~/g, ' ');
        if (k >= words.length) throw new Error(`caption of "${id}" has more words than the narration`);
        return { text, em, dim, t0: words[k].t0, t1: words[k++].t1 };
      })),
    }));
    if (k !== words.length) throw new Error(`caption of "${id}" has ${k} words, narration has ${words.length}`);
    cardObjs.forEach((c, i) => { c.t0 = c.lines[0][0].t0; const last = c.lines[c.lines.length - 1]; c.end = last[last.length - 1].t1; c.phrase = id; c.style = opts.style || 'cap'; });
    return { id, line, clip: [cutA, cutB], start, end: start + (cutB - cutA), t0: words[0].t0, t1: words[words.length - 1].t1, words, cards: cardObjs, style: opts.style || 'cap' };
  });
  const P = Object.fromEntries(phrases.map(p => [p.id, p]));
  // caption cards in order; each stays up until the next one starts (or a short hold after its last word)
  const cards = phrases.flatMap(p => p.cards);
  // …and never across a hard cut (the drop, the shout): there the card goes with the flash
  const CUTS = [T0, beat(48)];
  cards.forEach((c, i) => {
    const next = cards[i + 1]; c.t1 = Math.min(c.end + 0.55, next ? next.t0 : Infinity);
    for (const cut of CUTS) if (c.t0 < cut && c.t1 >= cut - 0.2) { c.t1 = cut; c.cut = true; }
  });

  // ------------------------------------------------------------------ scenes
  const B = beat;
  const SCENES = [
    { id: 'hook',   t: 0 },
    { id: 'reveal', t: B(0),    palette: 'brand' },
    { id: 'title',  t: B(4),    palette: 'brand' },
    { id: 'music',  t: B(8),    palette: 'music',  chip: 'Now Playing',          icon: 'note' },
    { id: 'hud',    t: B(16),   palette: 'hud',    chip: 'Volume & Brightness',  icon: 'speaker' },
    { id: 'pods',   t: B(20),   palette: 'pods',   chip: 'AirPods Battery',      icon: 'pods' },
    { id: 'cal',    t: B(24),   palette: 'cal',    chip: 'One-Click Join',       icon: 'cal' },
    { id: 'leave',  t: B(32),   palette: 'leave',  chip: 'Time to Leave',        icon: 'car',   whip: 1 },
    { id: 'focus',  t: B(33.5), palette: 'focus',  chip: 'Focus',                icon: 'moon',  whip: -1 },
    { id: 'charge', t: B(35),   palette: 'charge', chip: 'Charging',             icon: 'bolt',  whip: 1 },
    { id: 'lock',   t: B(36.5), palette: 'lock',   chip: 'Lock Screen',          icon: 'lock',  whip: -1 },
    { id: 'home',   t: B(38),   palette: 'home',   chip: 'Home View',            icon: 'home' },
    { id: 'brand',  t: B(44) },
    { id: 'shout',  t: B(48) },
    { id: 'end',    t: B(53) },
    { id: 'loop',   t: B(70) },
  ];
  SCENES.forEach((s, i) => { s.t1 = SCENES[i + 1] ? SCENES[i + 1].t : DURATION; });
  const S = Object.fromEntries(SCENES.map(s => [s.id, s]));

  // ------------------------------------------------------------------ the island: [time, shape, content]
  const ISLAND = [
    [0,        'idle',    null],
    [B(0),     'compact', 'music0'],
    [B(12),    'player',  'player'],
    [B(16),    'notif',   'volume'],
    [B(18),    'notif',   'brightness'],
    [B(20),    'notif',   'airpods'],
    [B(24),    'notif',   'calPeek'],
    [B(27),    'wide',    'calendar'],
    [B(32),    'notif',   'leave'],
    [B(33.5),  'notif',   'focus'],
    [B(35),    'notif',   'charging'],
    [B(36.5),  'notif',   'unlocked'],
    [B(38),    'idle',    null],
    [B(39),    'wide',    'home'],
    [B(44.5),  'idle',    null],
  ];
  const TRACK_FLIP = B(14);            // swipe: Midnight Drive → Ocean Static
  const VOLUME_STEPS = [0, 1, 2, 3, 4, 5].map(i => B(16.5) + i * BEAT / 4);
  const JOIN = B(29), DOWNLOAD = B(61);

  // ------------------------------------------------------------------ cursor (stage px unless `frame`)
  // island anchor (top centre of the screen) is stage (1200, 34)
  const NX = 1200, NY = 34;
  const CURSOR = [
    // hook: poke the dead notch twice
    { t: 1.75, x: NX + 420, y: NY + 420, o: 0 }, { t: 1.95, x: NX + 380, y: NY + 380, o: 1 }, { t: 2.42, x: NX + 30, y: NY + 34, o: 1 },
    { t: 2.95, x: NX + 30, y: NY + 34, o: 1 }, { t: 3.35, x: NX + 300, y: NY + 330, o: 0 },
    // music: click the island to open the player
    { t: B(10.2), x: NX + 560, y: NY + 420, o: 0 }, { t: B(10.6), x: NX + 520, y: NY + 380, o: 1 }, { t: B(11.9), x: NX + 70, y: NY + 26, o: 1 },
    { t: B(12.4), x: NX + 70, y: NY + 26, o: 1 }, { t: B(13.1), x: NX + 345, y: NY + 226, o: 1 }, { t: B(15.6), x: NX + 345, y: NY + 226, o: 1 }, { t: B(16), x: NX + 560, y: NY + 380, o: 0 },
    // calendar: hover to expand, then click Join
    { t: B(25.6), x: NX + 620, y: NY + 440, o: 0 }, { t: B(26), x: NX + 580, y: NY + 400, o: 1 }, { t: B(27), x: NX + 110, y: NY + 34, o: 1 },
    { t: B(27.5), x: NX + 110, y: NY + 34, o: 1 }, { t: B(28.75), x: NX + 352, y: NY + 164, o: 1 }, { t: B(31.4), x: NX + 352, y: NY + 164, o: 1 }, { t: B(32), x: NX + 460, y: NY + 300, o: 0 },
    // home: hover the idle notch
    { t: B(38), x: NX - 520, y: NY + 430, o: 0 }, { t: B(38.3), x: NX - 480, y: NY + 390, o: 1 }, { t: B(39), x: NX - 40, y: NY + 32, o: 1 },
    { t: B(39.6), x: NX - 40, y: NY + 32, o: 1 }, { t: B(40.8), x: NX - 250, y: NY + 292, o: 1 }, { t: B(43.4), x: NX - 250, y: NY + 292, o: 1 }, { t: B(44), x: NX - 300, y: NY + 330, o: 0 },
    // end card: click "Download now" (frame px)
    { t: B(59), x: 930, y: 1500, o: 0, frame: true }, { t: B(59.4), x: 900, y: 1470, o: 1, frame: true }, { t: B(60.8), x: 770, y: 1228, o: 1, frame: true },
    { t: B(62.2), x: 770, y: 1228, o: 1, frame: true }, { t: B(63.4), x: 900, y: 1400, o: 0, frame: true },
  ];
  const CLICKS = [
    { t: 2.45, kind: 'dead' }, { t: 2.66, kind: 'dead' },
    { t: B(12), kind: 'click' }, { t: JOIN, kind: 'click' }, { t: DOWNLOAD, kind: 'click' },
  ];

  // ------------------------------------------------------------------ drums (shared so the island's waveform can dance to them)
  // 16 steps per bar; sections say which layers play in which bars (bar n starts at beat 4n)
  const PATTERN = {
    kick:   [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
    clap:   [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0],
    hat:    [0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, .5],
    shaker: [.5, .3, .9, .4, .5, .3, .9, .4, .5, .3, .9, .4, .5, .3, .9, .4],
    rim:    [0, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0, .8, 0, 0, 1, 0],
    conga:  [0, 0, 0, 0, 0, 0, 0, .7, 0, 1, 0, 0, 0, .8, 0, .6],
  };
  // [first beat, last beat, layers]
  const SECTIONS = [
    [0, 8, 'kick clap hat bass chords lead pad'],                       // drop A: reveal + name
    [8, 16, 'kick clap hat bass chords pad'],                           // music
    [16, 24, 'kick clap hat shaker bass chords pad lead2'],             // hud + airpods
    [24, 32, 'kick clap hat shaker rim bass chords pad lead2'],         // calendar
    [32, 38, 'kick clap hat shaker rim conga bass chords pad lead'],    // rapid fire
    [38, 44, 'kick clap hat shaker rim bass chords pad lead2'],         // home
    [44, 48, 'pad chordsLP'],                                           // breakdown: "In Ghana…"
    [48, 68, 'kick clap hat shaker rim conga bass chords pad lead leadHi openhat'], // drop B: the shout, the face, the call to action
  ];
  function drumHits(name) {
    const out = [];
    for (const [a, b, layers] of SECTIONS) {
      if (!layers.split(' ').includes(name)) continue;
      for (let s = a * 4; s < b * 4; s++) { const v = PATTERN[name][s % 16]; if (v) out.push({ t: beat(s / 4), v, step: s % 16, b: s / 4 }); }
    }
    return out;
  }
  const kicks = drumHits('kick'), claps = drumHits('clap'), hats = drumHits('hat');

  // ------------------------------------------------------------------ sound effects, derived from the timeline above
  const AREA = { idle: 1, compact: 1.4, notif: 2.2, player: 15, wide: 18 };
  const cues = [];
  const cue = (t, type, o = {}) => cues.push(Object.assign({ t, type }, o));
  // hook: every word of "You paid for the notch" lands with a soft thump, then the dead clicks, the thud, the riser
  P.hook1.words.forEach((w, i) => cue(w.t0, 'thump', { gain: .5 + i * .1, pitch: i === 4 ? .8 : 1 }));
  P.hook2a.words.forEach((w, i) => cue(w.t0, 'thump', { gain: .4, pitch: 1.15 }));
  cue(P.hook2b.t0 + .16, 'thud');                           // lands when the word does
  cue(P.hook3.t0, 'thump', { gain: .7, pitch: .9 });
  cue(P.hook3.words[1].t0, 'thump', { gain: .9, pitch: .7 });
  cue(T0 - 1.5, 'riser', { dur: 1.5 });
  for (const c of CLICKS) cue(c.t, c.kind === 'dead' ? 'clickDead' : 'click');
  // the island: a whoosh up when it grows, down when it shrinks, a pop when a new notification lands
  ISLAND.forEach(([t, shape, content], i) => {
    if (i === 0) return;
    const prev = ISLAND[i - 1][1], grow = AREA[shape] / AREA[prev];
    if (t === T0) return;                                   // the reveal has its own impact
    if (grow > 3) cue(t, 'whooshUp'); else if (grow < 1 / 3) cue(t, 'whooshDown'); else if (shape === 'idle') cue(t, 'whooshDown', { gain: .6 }); else cue(t, 'morph');
  });
  cue(T0, 'impact', { big: 1 }); cue(T0, 'shout', { gain: .8 }); cue(T0 + .05, 'sparkle', { n: 14 });
  cue(B(2), 'whoosh', { pan: .3 }); cue(P.meet.words[1].t0, 'slam');
  cue(B(4) - .1, 'whooshOut'); cue(B(8) - .12, 'whip', { pan: -.4 });
  cue(P.music.words[5].t0 - .22, 'whooshUp', { gain: .6 }); cue(P.music.words[5].t0 + .06, 'pop', { pitch: 1.4 }); cue(P.music.words[5].t0 + .08, 'sparkle', { n: 5 });
  cue(TRACK_FLIP - .1, 'swipe'); cue(TRACK_FLIP, 'pop', { pitch: 1.2 });
  VOLUME_STEPS.forEach((t, i) => cue(t, 'tick', { step: i }));
  cue(B(18) + .1, 'shimmer', { dur: .7 });
  cue(B(20), 'pop'); cue(B(20) + .06, 'chime');
  cue(P.pods.words[3].t0, 'sparkle', { n: 6 });
  cue(B(24), 'pop', { pitch: .9 }); cue(B(24) + .05, 'ding');
  cue(JOIN + .08, 'success');
  for (const [id, sfx] of [['leave', 'carBeep'], ['focus', 'focusTone'], ['charge', 'chargeZip'], ['lock', 'unlock']]) { cue(S[id].t - .1, 'whip', { pan: S[id].whip * .5, gain: .8 }); cue(S[id].t + .02, sfx); }
  [0, .09, .18, .27].forEach((d, i) => cue(B(39) + .12 + d, 'bubble', { step: i }));
  cue(B(44) - .22, 'zoom');
  cue(B(48) - 2, 'riser', { dur: 2, big: 1 });
  cue(B(48), 'impact', { big: 1 }); cue(B(48), 'shout', { gain: 1 }); cue(B(48) + .05, 'sparkle', { n: 18 });
  cue(P.ghana.words[1].t0, 'pop', { pitch: 1.1, gain: .7 });
  cue(P.face.words[4].t0, 'ding', { gain: .7 });
  cue(B(53) - .1, 'whoosh', { pan: -.2 });
  cue(P.free.words[0].t0, 'slam', { gain: .8 });
  [P.free.words[2].t0, P.open.t0, P.account.t0].forEach((t, i) => cue(t, 'chip', { step: i }));
  cue(B(59), 'pop', { pitch: 1.3 });
  cue(DOWNLOAD + .08, 'success', { gain: 1.1 }); cue(DOWNLOAD + .1, 'sparkle', { n: 12 });
  cue(P.send.t0 - .05, 'whoosh', { pan: .3, gain: .7 });
  cue(B(68), 'impact', {}); cue(B(68), 'shout', { gain: .55 });
  cue(B(70), 'whooshDown', { gain: .7 });
  cues.sort((a, b) => a.t - b.t);

  const SCORE = { BPM, BEAT, T0, END, DURATION, FPS, beat, phrases, P, cards, SCENES, S, ISLAND, AREA, TRACK_FLIP, VOLUME_STEPS, JOIN, DOWNLOAD,
    NX, NY, CURSOR, CLICKS, PATTERN, SECTIONS, drumHits, kicks, claps, hats, cues };
  if (node) module.exports = SCORE; else root.SCORE = SCORE;

  // `node score.js` prints the timeline
  if (node && require.main === module) {
    const f = t => t.toFixed(2).padStart(6);
    console.log(`duration ${DURATION}s · ${BPM} BPM · drop at ${T0}s\n\nscenes`);
    for (const s of SCENES) console.log(`  ${f(s.t)}  ${s.id}`);
    console.log('\nnarration');
    for (const p of phrases) console.log(`  ${f(p.t0)} → ${f(p.t1)}  ${p.id.padEnd(9)} ${p.cards.map(c => c.lines.map(l => l.map(w => w.text).join(' ')).join(' / ')).join('  ·  ')}`);
    console.log(`\n${cues.length} sound cues: ` + [...new Set(cues.map(c => c.type))].join(', '));
  }
})(typeof window !== 'undefined' ? window : globalThis);
