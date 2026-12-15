#!/usr/bin/env node
// Builds the whole soundtrack from code: an original afro-house score (D minor, 120 BPM), every sound effect,
// the processed narration and the crowd's "Eeei!", mixed and mastered to -14 LUFS.
//
//   node build-audio.js [out.wav]            → build/soundtrack.wav (48 kHz, 24-bit stereo)
//   STEMS=dir node build-audio.js            also writes each bus as its own WAV, for inspection
//
// Nothing is sampled or downloaded: drums, bass, chords, lead, risers, impacts and UI sounds are synthesized
// below. Timing comes from score.js, the same file the picture is drawn from. Needs Node and ffmpeg (decoding).
'use strict';
const fs = require('fs'), path = require('path');
const D = require('./lib/dsp.js');
const { SR, TAU, Stereo, db, toDb, sec, midi, osc, fm, noise, rng, decayEnv, ahr, fadeEdges, lp, hp, bp, peak, biquad, svf, sat, mul, sum, normalize, rms,
  varispeed, stretch, reverb, pingPong, chorus, follow, compGain, compress, limit, split, lufs, writeWav, readAudio, clamp, lerp } = D;
const SCORE = require('./score.js');
const { beat, BEAT, T0, DURATION, P, phrases, cues, SECTIONS, PATTERN } = SCORE;
const VO = require('./vo/vo.js');

const OUT = process.argv[2] || path.join(__dirname, 'build', 'soundtrack.wav');
const STEMS = process.env.STEMS;
const N = sec(DURATION), STEP = BEAT / 4;
const bus = () => new Stereo(N);
const rand = rng(2026);

// ====================================================================== drums
function kick() {
  const n = sec(.5), y = new Float32Array(n); let ph = 0;
  for (let i = 0; i < n; i++) {
    const t = i / SR; ph += (47 + 115 * Math.exp(-t / .03) + 70 * Math.exp(-t / .006)) / SR;
    y[i] = Math.sin(TAU * ph) * Math.min(1, t / .0015) * Math.exp(-t / .15);
  }
  const click = mul(bp(noise(sec(.012), 11), 3200, 1.2), decayEnv(sec(.012), .0025, .0003), .7);
  const knock = mul(osc(sec(.08), t => 190 + 110 * Math.exp(-t / .01)), decayEnv(sec(.08), .018, .0005), .4);   // the part of a kick a phone speaker can play
  return fadeEdges(hp(sat(sum(sat(y, 1.7), click, knock), 1.1), 28), 0, .02);
}
function clap(seed) {
  const n = sec(.4), one = sd => {
    const e = new Float32Array(n);
    for (let i = 0; i < n; i++) { const t = i / SR; let v = 0; for (const o of [0, .011, .021, .031]) if (t >= o) v = Math.max(v, Math.exp(-(t - o) / (o > .03 ? .085 : .006))); e[i] = v; }
    const x = mul(noise(n, sd), e);
    return sum(hp(bp(x, 1500, .8), 600), mul(hp(x, 3500), .45));
  };
  const s = new Stereo(n); s.L = one(seed); s.R = one(seed + 7);
  const body = mul(osc(n, t => 190 + 60 * Math.exp(-t / .02)), decayEnv(n, .045), .25); // a little snare-like weight
  return s.add(body, 0, 1);
}
function hat(open, seed) {
  const n = sec(open ? .45 : .09), x = noise(n, seed);
  const y = peak(hp(hp(x, 7200, .8), 6500, .7), 10500, 4, 1.2);
  return mul(y, decayEnv(n, open ? .13 : .02, .0005));
}
function shaker(seed) {
  const n = sec(.13), e = new Float32Array(n);
  for (let i = 0; i < n; i++) { const t = i / SR; e[i] = Math.min(1, t / .014) * Math.exp(-Math.max(0, t - .014) / .028); }
  return mul(hp(bp(noise(n, seed), 6200, .7), 3500), e);
}
function rim() {
  const n = sec(.12), b = new Float32Array(n), r = rng(5); for (let i = 0; i < sec(.0015); i++) b[i] = r() * 2 - 1;
  return normalize(sum(bp(b, 1850, 14), mul(bp(b, 560, 7), .6)), .9);
}
function conga(f, seed) {
  const n = sec(.3), body = mul(osc(n, t => f * (1 + .09 * Math.exp(-t / .013))), decayEnv(n, .09, .001));
  const slap = mul(bp(noise(n, seed), 2400, 1.5), decayEnv(n, .009, .0005), .35);
  return sum(body, slap);
}
function snare(seed) {
  const n = sec(.22);
  return sum(mul(hp(bp(noise(n, seed), 2500, .5), 300), decayEnv(n, .06, .0005), .8), mul(osc(n, t => 185 + 50 * Math.exp(-t / .015)), decayEnv(n, .05), .6));
}

// ====================================================================== tonal instruments
// log-drum flavoured bass: a sine with a fast downward chirp, a little 2nd/3rd harmonic for small speakers
function bassNote(f, dur, vel = 1) {
  const n = sec(dur + .12), y = new Float32Array(n); let ph = 0;
  for (let i = 0; i < n; i++) {
    const t = i / SR; ph += f * (1 + .8 * Math.exp(-t / .011)) / SR;
    const a = Math.min(1, t / .003) * Math.exp(-t / .3) * (t > dur ? Math.max(0, 1 - (t - dur) / .1) : 1);
    y[i] = (Math.sin(TAU * ph) + .42 * Math.sin(2 * TAU * ph) * Math.exp(-t / .1) + .2 * Math.sin(3 * TAU * ph) * Math.exp(-t / .06)) * a * vel;
  }
  const grit = mul(lp(osc(n, f * 2, 'saw'), 1300), decayEnv(n, .16, .003), .28 * vel);  // an octave up, so the line survives small speakers
  return lp(sat(sum(y, grit), 1.8), 2400);
}
// synth pluck: saw + square into a low-pass whose cutoff snaps shut
function pluck(m, vel = 1, bright = 1, len = .5) {
  const f = midi(m), n = sec(len), raw = sum(osc(n, f * 1.003, 'saw', rand()), mul(osc(n, f * .997, 'square', rand()), .5), mul(osc(n, f * 2.001, 'saw', rand()), .25));
  const y = svf(raw, t => 900 + (3000 + 4500 * vel) * bright * Math.exp(-t / .08), 1.1);
  return mul(y, decayEnv(n, .19 + .1 * vel, .002), .3 * vel);
}
// kalimba-like lead: FM tine with an inharmonic partial that dies fast
function tine(m, vel = 1) {
  const f = midi(m), n = sec(.9);
  const a = mul(fm(n, f, 5.07, t => 1.5 * vel * Math.exp(-t / .022)), decayEnv(n, .32, .0015));
  const b = mul(osc(n, f * 2), decayEnv(n, .12, .001), .22), thunk = mul(bp(noise(n, m), f * 2, 3), decayEnv(n, .008, .0005), .5);
  return mul(sum(a, b, thunk), 1, .5 * vel);
}
// bright saw that doubles the lead in the last drop
function sawLead(m, vel = 1) {
  const f = midi(m), n = sec(.45), raw = sum(osc(n, f * 1.004, 'saw', rand()), osc(n, f * .996, 'saw', rand()));
  return mul(svf(raw, t => 900 + 5200 * Math.exp(-t / .09), 1.4), decayEnv(n, .16, .003), .16 * vel);
}
function bell(f, tau = .45, idx = 1.3, ratio = 3.5) {
  const n = sec(tau * 4.5);
  return mul(sum(fm(n, f, ratio, t => idx * Math.exp(-t / (tau * .5))), mul(osc(n, f * 2.76), decayEnv(n, tau * .3), .18)), decayEnv(n, tau, .002));
}
// supersaw pad for one chord (unfiltered; the arrangement filters and pumps it)
function padChord(notes, dur) {
  const n = sec(dur + .6), s = new Stereo(n);
  for (const m of notes) for (let v = 0; v < 5; v++) {
    const cents = (v - 2) * 8 + (rand() - .5) * 4, x = osc(n, midi(m) * Math.pow(2, cents / 1200), 'saw', rand());
    s.add(x, 0, .05, (v - 2) / 2.4);
  }
  return s.mulEnv(ahr(n, .35, .6));
}

// ====================================================================== harmony
const CH = {  // upper voices (pluck/pad) and bass root
  Dm: { up: [65, 69, 72, 76], pad: [50, 57, 65, 69, 72], root: 38 },   // Dm9
  Bb: { up: [62, 65, 69, 72], pad: [46, 53, 62, 65, 69], root: 34 },   // B♭maj9
  F:  { up: [64, 67, 69, 72], pad: [41, 53, 60, 64, 67], root: 41 },   // Fmaj9
  C:  { up: [64, 67, 69, 74], pad: [48, 55, 64, 67, 69], root: 36 },   // C6/9
};
const PROG = ['Dm', 'Bb', 'F', 'C'];
// bar 16 is the cadence B♭ → C that lands on the final D minor hit
const chordAt = step => { const bar = Math.floor(step / 16); return CH[bar === 16 ? (step % 16 < 8 ? 'Bb' : 'C') : PROG[((bar % 4) + 4) % 4]]; };
const LEAD = [ // one note per [step, midi]; a four-bar phrase in D minor pentatonic
  [[0, 81], [3, 81], [6, 79], [8, 77], [10, 74], [13, 77]],
  [[0, 77], [3, 77], [6, 74], [8, 77], [10, 79], [13, 81]],
  [[0, 81], [3, 84], [6, 81], [8, 79], [10, 77], [13, 81]],
  [[0, 79], [3, 79], [6, 76], [8, 79], [10, 84], [13, 86]],
];
const CHORD_STEPS = { 0: 1, 3: .7, 6: .85, 8: .9, 11: .7, 14: .8 };
const BASS_STEPS = { 0: [0, 2.6, 1], 3: [0, 1.2, .7], 6: [12, 1.6, .8], 8: [0, 2.2, .95], 11: [0, 1.2, .7], 14: [7, 1.4, .75] };

// ====================================================================== score → buses
const drums = bus(), bass = bus(), chords = bus(), lead = bus(), pad = bus(), fx = bus(), sfx = bus();
// one-shots, each normalized to full scale so the numbers in the arrangement below are the actual mix levels
const nrm = x => (x instanceof Stereo ? x.gain(1 / x.peak()) : normalize(x, 1));
const one = { kick: nrm(kick()), rim: nrm(rim()), claps: [clap(21), clap(33), clap(45)].map(nrm), hatsC: [0, 1, 2, 3].map(i => nrm(hat(false, 60 + i))), hatO: nrm(hat(true, 77)),
  shakers: [0, 1, 2, 3].map(i => nrm(shaker(90 + i))), congaHi: nrm(conga(294, 3)), congaLo: nrm(conga(220, 4)), snare: nrm(snare(8)) };
const kickTimes = [];
for (const [a, b, layerStr] of SECTIONS) {
  const L = new Set(layerStr.split(' '));
  for (let s = a * 4; s < b * 4; s++) {
    const t = beat(s / 4), st = s % 16, bar = Math.floor(s / 16), ch = chordAt(s), hum = .92 + rand() * .16;
    const preDrop = (s >= 31 * 4 && s < 32 * 4);                       // last beat before the rapid-fire run: drums step back for a fill
    if (L.has('kick') && PATTERN.kick[st] && !preDrop) { drums.add(one.kick, t, .8); kickTimes.push(t); }
    if (L.has('clap') && PATTERN.clap[st]) drums.add(one.claps[s % 3], t, .7);
    if (L.has('hat') && PATTERN.hat[st]) {
      if (L.has('openhat') && (st === 2 || st === 10)) drums.add(one.hatO, t, .36, .25);
      else drums.add(one.hatsC[s % 4], t, .44 * PATTERN.hat[st] * hum, .25);
    }
    if (L.has('shaker')) drums.add(one.shakers[s % 4], t, .32 * PATTERN.shaker[st] * hum, -.35);
    if (L.has('rim') && PATTERN.rim[st]) drums.add(one.rim, t, .36 * PATTERN.rim[st], .45);
    if (L.has('conga') && PATTERN.conga[st]) drums.add(st === 9 ? one.congaLo : one.congaHi, t, .42 * PATTERN.conga[st], -.5);
    if (preDrop) drums.add(st % 2 ? one.congaLo : one.congaHi, t, .26 + .08 * (st - 12), st % 2 ? -.4 : .4);
    if (L.has('bass') && BASS_STEPS[st]) { const [semi, len, v] = BASS_STEPS[st]; bass.add(bassNote(midi(ch.root + semi), len * STEP, v), t, .5); }
    if ((L.has('chords') || L.has('chordsLP')) && CHORD_STEPS[st]) {
      const lpMode = L.has('chordsLP'), open = lpMode ? .12 + .5 * (s - a * 4) / ((b - a) * 4) : 1;   // breakdown: the filter opens as the riser climbs
      ch.up.forEach((m, i) => chords.add(pluck(m, CHORD_STEPS[st] * hum, open), t, lpMode ? .8 : 1, (i - 1.5) / 2.2));
    }
    for (const [name, gain, fn, oct] of [['lead', 1, tine, 0], ['lead2', .6, tine, 0], ['leadHi', .8, sawLead, 0]]) {   // leadHi: a saw doubling the tine in the last drop
      if (!L.has(name)) continue;
      for (const [ls, m] of LEAD[((bar % 4) + 4) % 4]) if (ls === st && (name !== 'lead2' || ls < 8)) lead.add(fn(m + oct, .8 + .2 * (ls === 0)), t, gain, name === 'leadHi' ? .35 : -.15);
    }
    if (L.has('pad') && (st === 0 || s === a * 4 || (bar === 16 && st === 8))) {
      const until = Math.min(b * 4, bar === 16 && st < 8 ? s + 8 - st : (bar + 1) * 16);
      pad.add(padChord(ch.pad, (until - s) * STEP), t, 1);
    }
  }
}
// intro: one held D minor 9 under the hook, a ticking clock, then silence for "nothing"
pad.add(padChord(CH.Dm.pad, T0 - .25), 0, 1);
[0, .5, 1, 1.5, 2, 2.5].forEach((t, i) => drums.add(mul(one.rim, 1, i % 2 ? .75 : 1), t, .16, i % 2 ? .3 : -.3));
// last bar: snare roll into the second drop (16ths, then 32nds), cut dead one 16th before it
for (let i = 0; i < 12; i++) { const t = beat(47) + (i < 4 ? i * STEP / 1 : .5 * BEAT + (i - 4) * STEP / 2); if (t < beat(48) - STEP * .9) drums.add(one.snare, t, .14 + .035 * i); }
for (let i = 0; i < 6; i++) drums.add(one.snare, T0 - .75 + i * STEP, .12 + .045 * i);
// the final hit: D minor 9, the lead's last note left ringing, the pad falling away for the loop
const FIN = beat(68);
CH.Dm.up.concat(50, 86).forEach((m, i) => chords.add(pluck(m, 1, 1, 1.2), FIN, .85, (i - 2.5) / 3));
lead.add(tine(86, 1), FIN, 1, 0); lead.add(tine(74, 1), FIN, .7, .2);
bass.add(bassNote(midi(38), 1.6, 1), FIN, .45);
pad.add(padChord(CH.Dm.pad, DURATION - FIN - .5), FIN, 1);

// pad: filter automation (dark in the hook and the breakdown, open in the drops) and side-chain pump from the kick
const padCut = t => {
  if (t < T0) return 260 + 900 * Math.pow(t / T0, 2);
  if (t >= beat(44) && t < beat(48)) return 500 + 2600 * Math.pow((t - beat(44)) / (4 * BEAT), 2);
  if (t >= FIN) return Math.max(240, 2600 * Math.exp(-(t - FIN) / .5));
  return 2400 + 500 * Math.sin(t * .9);
};
pad.L = svf(pad.L, padCut, .9); pad.R = svf(pad.R, padCut, .9);
const pump = new Float32Array(N).fill(1);
for (const tk of kickTimes) { const o = sec(tk), len = sec(.3); for (let i = 0; i < len && o + i < N; i++) pump[o + i] = Math.min(pump[o + i], 1 - .62 * Math.pow(1 - i / len, 2.2)); }
const padLevel = t => (t < T0 ? .75 : t >= FIN ? .9 : t >= beat(44) && t < beat(48) ? .9 : .55);
for (let i = 0; i < N; i++) { const g = pump[i] * padLevel(i / SR); pad.L[i] *= g; pad.R[i] *= g; const gb = .35 + .65 * pump[i]; bass.L[i] *= gb; bass.R[i] *= gb; }
const padW = chorus(pad, .004, .5, .55);
// the hard stops: the bar before each drop goes silent a 16th early so the downbeat hits out of nothing
const mute = (b, t0, t1) => { const a = sec(t0), z = sec(t1), f = sec(.012); for (let i = a; i < z && i < N; i++) { const g = Math.min(1, Math.max(0, (a + f - i) / f)); b.L[i] *= g; b.R[i] *= g; } };

// ====================================================================== sound effects
const mono2 = (x, pan = 0, g = 1) => Stereo.from(x, pan, g);
// band-passed noise whose centre sweeps: the body of every whoosh. f(t01)→Hz, amp(t01)→gain
function sweepNoise(dur, f, amp, seed, Q = 1.3) {
  const n = sec(dur), y = svf(noise(n, seed), t => f(t / dur), Q, 'bp'), e = new Float32Array(n);
  for (let i = 0; i < n; i++) e[i] = amp(i / n);
  return mul(y, e);
}
const bellAmp = p => Math.pow(Math.sin(Math.PI * clamp(p)), 2);
const expo = (a, b) => p => a * Math.pow(b / a, p);
function panSweep(x, from, to) { const s = new Stereo(x.length); for (let i = 0; i < x.length; i++) { const a = (lerp(from, to, i / x.length) + 1) * Math.PI / 4; s.L[i] = x[i] * Math.cos(a) * Math.SQRT2; s.R[i] = x[i] * Math.sin(a) * Math.SQRT2; } return s; }
const glide = (dur, f0, f1, tau, g = 1) => { const n = sec(dur); return mul(osc(n, t => f1 + (f0 - f1) * Math.exp(-t / (dur * .35))), decayEnv(n, tau, .003), g); };

const SFX = {
  thump: ({ pitch = 1 }) => mono2(sum(mul(osc(sec(.4), t => (62 + 45 * Math.exp(-t / .03)) * pitch), decayEnv(sec(.4), .1, .002)), mul(lp(noise(sec(.02), 3), 900), decayEnv(sec(.02), .005), .5)), 0, .5),
  thud: () => { const n = sec(.9), y = sum(mul(osc(n, t => 50 + 42 * Math.exp(-t / .05)), decayEnv(n, .22, .002)), mul(lp(noise(n, 9), 500), decayEnv(n, .05, .001), .6)); return mono2(sat(y, 1.8), 0, .75).add(reverb(mul(y, 1, .5), { room: .5, tail: 1 }), 0, .5); },
  click: () => {
    const n = sec(.16), y = new Float32Array(n), down = mul(bp(noise(sec(.02), 31), 3400, 2.2), decayEnv(sec(.02), .0022, .0002)), up = mul(bp(noise(sec(.02), 37), 4700, 2.5), decayEnv(sec(.02), .0018, .0002), .5);
    const body = mul(osc(sec(.03), 190), decayEnv(sec(.03), .007, .0005), .7);
    y.set(sum(down, body)); for (let i = 0; i < up.length; i++) y[sec(.072) + i] += up[i];
    return mono2(y, 0, .9).add(reverb(y, { room: .2, tail: .25, lowcut: 500 }), 0, .7);
  },
  clickDead: () => { const y = sum(mul(lp(noise(sec(.03), 41), 1500), decayEnv(sec(.03), .004, .0003), 1.2), mul(osc(sec(.12), t => 150 + 60 * Math.exp(-t / .01)), decayEnv(sec(.12), .028, .001), .9)); return mono2(y, 0, .8); },
  riser: ({ dur, big }) => {
    const n = sec(dur), air = sweepNoise(dur, expo(350, 9500), p => Math.pow(p, 2.4), 51, 1.1);
    const tone = mul(svf(osc(n, t => 146.83 * Math.pow(big ? 4 : 2, t / dur), 'saw'), t => 400 + 5000 * t / dur, 1.2), Float32Array.from({ length: n }, (_, i) => { const p = i / n; return Math.pow(p, 2) * (.6 + .4 * Math.sin(TAU * (3 * p + 9 * p * p))); }), .22);
    const y = fadeEdges(sum(air, tone), .01, .004);
    return panSweep(y, -.3, .3).gain(big ? .55 : .45).add(reverb(y, { room: .7, tail: .2 }), 0, .2);
  },
  impact: ({ big }) => {
    const n = sec(2.2), sub = sat(mul(osc(n, t => 45 + 48 * Math.exp(-t / .07)), decayEnv(n, big ? .5 : .38, .002)), 2);
    const crack = mul(lp(noise(n, 61), 2600), decayEnv(n, .09, .0008), .7);
    const s = mono2(sum(sub, crack), 0, .85), crash = new Stereo(n);
    crash.L = mul(hp(noise(n, 62), 4200), decayEnv(n, big ? .5 : .32, .001), .2); crash.R = mul(hp(noise(n, 63), 4200), decayEnv(n, big ? .5 : .32, .001), .2);
    return s.add(crash).add(reverb(sum(crack, mul(sub, 1, .25)), { room: .88, damp: .3, tail: 2.2 }), 0, .55);
  },
  sparkle: ({ n: count }) => {
    const s = new Stereo(sec(1.4)), r = rng(count * 13), scale = [86, 89, 91, 93, 96, 98, 101];
    for (let i = 0; i < count; i++) s.add(mul(bell(midi(scale[Math.floor(r() * scale.length)]), .09, .6, 2), 1, .14), .02 + r() * .42, 1, r() * 1.6 - .8);
    return s.add(reverb(s, { room: .6, tail: 1, lowcut: 1500 }), 0, .5);
  },
  whoosh: ({ pan = 0 }) => panSweep(sweepNoise(.36, p => 500 + 2300 * bellAmp(p), bellAmp, 71), -pan, pan).gain(.5),
  whooshUp: () => panSweep(sum(sweepNoise(.34, expo(280, 3400), p => Math.pow(bellAmp(Math.pow(p, .7)), 1.2), 72), glide(.3, 240, 620, .12, .22)), -.25, .25).gain(.55),
  whooshDown: () => panSweep(sum(sweepNoise(.3, expo(3200, 300), bellAmp, 73), glide(.26, 620, 250, .1, .2)), .25, -.25).gain(.5),
  morph: () => mono2(sum(sweepNoise(.17, expo(900, 2600), bellAmp, 74), glide(.12, 620, 880, .04, .25)), 0, .42),
  whooshOut: () => panSweep(lp(sweepNoise(.7, expo(2400, 260), p => bellAmp(Math.pow(p, .6)), 75, .9), 3000), 0, 0).gain(.5),
  whip: ({ pan = 0 }) => panSweep(sweepNoise(.24, p => 900 + 4200 * bellAmp(p), bellAmp, 76, 1.6), -pan * 1.6, pan * 1.6).gain(.5),
  zoom: () => { const y = sum(sweepNoise(.5, expo(250, 6000), p => Math.pow(p, 1.8), 77), mul(osc(sec(.5), t => 50 + 90 * t), Float32Array.from({ length: sec(.5) }, (_, i) => Math.pow(i / sec(.5), 2)), .5)); return mono2(fadeEdges(y, .01, .01), 0, .6); },
  slam: () => { const n = sec(.8), y = sum(sat(mul(osc(n, t => 46 + 44 * Math.exp(-t / .04)), decayEnv(n, .2, .002)), 1.6), mul(bp(noise(n, 81), 2100, .8), decayEnv(n, .03, .0005), .45)); return mono2(y, 0, .7).add(reverb(y, { room: .6, tail: 1 }), 0, .35); },
  swipe: () => panSweep(hp(sweepNoise(.2, expo(2500, 7000), bellAmp, 82), 1800), .5, -.5).gain(.45),
  pop: ({ pitch = 1 }) => mono2(sum(mul(osc(sec(.2), t => (1050 - 640 * Math.exp(-t / .016)) * pitch), decayEnv(sec(.2), .05, .001), .8), mul(noise(sec(.004), 83), .15)), 0, .5),
  tick: ({ step }) => { const f = midi([86, 88, 89, 91, 93, 96][step]); return mono2(sum(mul(osc(sec(.15), f), decayEnv(sec(.15), .03, .001), .7), mul(osc(sec(.15), f * 2, 'tri'), decayEnv(sec(.15), .012, .0005), .25)), -.3 + step * .12, .42); },
  shimmer: ({ dur }) => { const s = panSweep(hp(sweepNoise(dur, expo(3500, 9000), p => bellAmp(Math.pow(p, .8)), 84, .8), 3000), -.4, .4).gain(.3); s.add(glide(dur, 1400, 2800, dur * .6, .08), 0, 1); return s; },
  chime: () => { const s = new Stereo(sec(2.4)); s.add(mul(bell(880, .4), 1, .32), 0, 1, -.2); s.add(mul(bell(1174.66, .5), 1, .34), .11, 1, .2); return s.add(reverb(s, { room: .7, tail: 1.6, lowcut: 600 }), 0, .6); },
  ding: () => { const s = new Stereo(sec(1.6)); s.add(mul(bell(698.46, .28, .9, 4), 1, .34), 0, 1, -.1); s.add(mul(bell(880, .3, .9, 4), 1, .26), .07, 1, .15); return s.add(reverb(s, { room: .5, tail: 1, lowcut: 500 }), 0, .4); },
  success: () => { const s = new Stereo(sec(2)); [1174.66, 1396.91, 1760].forEach((f, i) => s.add(mul(bell(f, .3, 1, 3), 1, .3), i * .06, 1, -.3 + i * .3)); return s.add(reverb(s, { room: .65, tail: 1.4, lowcut: 700 }), 0, .5); },
  carBeep: () => { const s = new Stereo(sec(.4)), b = mul(sum(osc(sec(.06), 987.77), mul(osc(sec(.06), 987.77 * 3), .2)), ahr(sec(.06), .004, .012), .28); s.add(b, 0, 1, -.2); s.add(b, .11, 1, .2); return s; },
  focusTone: () => { const n = sec(.7), y = mul(sum(osc(n, 293.66), mul(osc(n, 440), .6), mul(osc(n, 587.33), .3)), ahr(n, .08, .45), .26); return mono2(y, 0, 1).add(reverb(y, { room: .7, tail: 1 }), 0, .5); },
  chargeZip: () => { const n = sec(.26), y = sum(mul(osc(n, t => 380 * Math.pow(3.6, t / .22)), ahr(n, .01, .06), .3), mul(lp(osc(n, t => 95 * Math.pow(2.5, t / .22), 'saw'), 1800), ahr(n, .01, .05), .18)); const s = mono2(y, 0, 1); s.add(mul(bell(1760, .12, .6, 2), 1, .22), .2, 1); return s; },
  unlock: () => { const s = new Stereo(sec(.6)), c = mul(bp(noise(sec(.03), 91), 1900, 3), decayEnv(sec(.03), .004, .0003), 1.1); s.add(c, 0, 1, -.15); s.add(mul(c, 1, .7), .05, 1, .15); s.add(glide(.18, 620, 990, .07, .22), .07, 1); return s; },
  bubble: ({ step }) => mono2(mul(osc(sec(.16), t => (720 + step * 150) - (360 + step * 60) * Math.exp(-t / .018)), decayEnv(sec(.16), .045, .001), .5), -.45 + step * .3, .5),
  chip: ({ step }) => { const s = mono2(mul(bell(midi([74, 77, 81][step]), .2, 1, 4), 1, .36), -.3 + step * .3, 1); s.add(mul(osc(sec(.1), t => 800 - 400 * Math.exp(-t / .012)), decayEnv(sec(.1), .03, .001), .3), 0, 1); s.add(mul(lp(noise(sec(.03), 95), 2500), decayEnv(sec(.03), .006), .4), 0, 1); return s; },
};

// how loud each effect sits: peak level in dBFS before the master (the cue's own gain multiplies this)
const LEVEL = { thump: -11, thud: -13, click: -9, clickDead: -11, riser: -9, impact: -3, sparkle: -19, whoosh: -17, whooshUp: -15, whooshDown: -16, morph: -18, whooshOut: -16,
  whip: -15, zoom: -9, slam: -9, swipe: -17, pop: -14, tick: -14, shimmer: -19, chime: -13, ding: -14, success: -13, carBeep: -16, focusTone: -15, chargeZip: -15, unlock: -13,
  bubble: -15, chip: -12, shout: -4 };
const made = {};
function effect(c) {   // render once per distinct parameter set, level it, reuse
  const { t, gain, ...params } = c, key = JSON.stringify(params);
  if (!made[key]) { const st = c.type === 'shout' ? crowd() : SFX[c.type](c); made[key] = st.gain(db(LEVEL[c.type]) / st.peak()); }
  return made[key];
}

// ====================================================================== the crowd: "Eeei!"
// sixteen voices each say a long "Ay!"; every take is pitched up a little with a rising scoop (people shout
// higher than they talk), then they are staggered, spread across the room, driven and glued into one shout
function crowd() {
  const r = rng(77), s = new Stereo(sec(2.8)), n = VO.shout.length;
  const seats = VO.shout.map((_, i) => i).sort(() => r() - .5);
  VO.shout.forEach((v, i) => {
    const x = normalize(readAudio(path.join(__dirname, 'vo', `shout-${v}.flac`), 'highpass=f=110'), 1);
    const up = /^.m_/.test(v) ? 2.5 + r() * 2 : 1 + r() * 1.5;
    const hi = varispeed(x, t => Math.pow(2, (up - 1.8 * Math.exp(-t / .06) + 1.5 * Math.min(1, t / .45)) / 12));
    const y = stretch(hi, 1.5).slice(0, sec(1.05));                                  // hold the vowel: "Eeeeei!"
    s.add(fadeEdges(y, .018, .16), .005 + r() * .04, .7 + r() * .5, seats[i] / (n - 1) * 1.6 - .8);
  });
  const out = s.map(x => peak(peak(hp(sat(x, 2), 170), 1500, 2.5, .8), 3200, 3, 1));
  compress(out, { threshold: -20, ratio: 4, attack: .004, release: .1 });
  out.add(reverb(out, { room: .55, damp: .4, tail: 1.3, lowcut: 300, predelay: .012 }), 0, .3);
  return out;
}

// ====================================================================== narration
// each phrase is a run of words cut out of a rendered line: EQ + de-harsh + compression, then placed on the timeline
const VO_CHAIN = 'highpass=f=85,equalizer=f=240:t=q:w=1.1:g=-2,equalizer=f=3300:t=q:w=1.3:g=2.5,equalizer=f=9000:t=q:w=1:g=2';
function narration() {
  const dry = new Float32Array(N), cache = {};
  for (const p of phrases) {
    const x = cache[p.line] || (cache[p.line] = readAudio(path.join(__dirname, 'vo', p.line + '.flac'), VO_CHAIN));
    const a = sec(p.clip[0]), b = Math.min(x.length, sec(p.clip[1])), seg = fadeEdges(x.slice(a, b), .008, .012), o = sec(p.start);
    for (let i = 0; i < seg.length && o + i < N; i++) if (o + i >= 0) dry[o + i] += seg[i];
  }
  // level, then a firm compressor so every word lands, then a touch of de-essing
  const speech = dry.filter(v => Math.abs(v) > .004);
  const g0 = db(-21) / rms(speech);
  let y = mul(dry, 1, g0);
  y = mul(y, compGain(y, { threshold: -24, ratio: 3.2, attack: .004, release: .09, knee: 8 }), db(5));
  const [lo, hi] = split(y, 5800), ess = compGain(hi, { threshold: -34, ratio: 3, attack: .001, release: .05, knee: 4 });
  for (let i = 0; i < N; i++) y[i] = lo[i] + hi[i] * ess[i];
  return y;
}

// ====================================================================== mix
const t0 = Date.now(), log = (...a) => console.log(...a);
// sound effects from the cue list
const FX_BUS = new Set(['riser', 'impact', 'zoom', 'shout']);
for (const c of cues) {
  if (!SFX[c.type] && c.type !== 'shout') throw new Error('no sound for cue ' + c.type);
  (FX_BUS.has(c.type) ? fx : sfx).add(effect(c), c.t - (c.type === 'shout' ? .012 : 0), c.gain === undefined ? 1 : c.gain);
}
// reverse cymbal swells into the section changes
const swell = (t, dur, g) => { const n = sec(dur), y = mul(hp(noise(n, 5 + Math.round(t)), 5000), Float32Array.from({ length: n }, (_, i) => Math.pow(i / n, 3)), g); fx.add(panSweep(fadeEdges(y, .01, .003), -.5, .5), t - dur, 1); };
swell(T0, 1.1, .1); swell(beat(8), .5, .04); swell(beat(16), .5, .035); swell(beat(24), .5, .035); swell(beat(32), .6, .05); swell(beat(48), 1.2, .1); swell(FIN, .6, .06);

// music buses: space and glue
const chordWet = pingPong(chords, BEAT * .75, .34, { damp: 3000 }), leadWet = pingPong(lead, BEAT * .75, .42, { damp: 4200 });
const music = bus();
music.add(drums, 0, 1).add(reverb(drums.map(x => hp(x, 900)), { room: .3, tail: .6, lowcut: 900 }), 0, .1);
const chordsEQ = chords.map(x => biquad(x, 'hishelf', 3000, .7, 3));
music.add(bass, 0, 1).add(chordsEQ, 0, .72).add(chordWet, 0, .28).add(reverb(chords, { room: .6, tail: 1.5, lowcut: 400 }), 0, .15);
music.add(lead, 0, .8).add(leadWet, 0, .36).add(reverb(lead, { room: .7, tail: 1.8, lowcut: 600 }), 0, .22);
music.add(padW, 0, 1);
// tilt the score toward what a phone speaker can play: a little less sub, a little more air
{ const t = music.map(x => biquad(biquad(biquad(x, 'loshelf', 110, .7, -4), 'peak', 3000, .6, 3.5), 'hishelf', 6500, .7, 2.5)); music.L = t.L; music.R = t.R; }
for (const b of [music]) { mute(b, T0 - .11, T0 - .002); mute(b, beat(48) - STEP * .95, beat(48) - .002); }
for (const b of [fx]) { /* risers already end on the downbeat */ }
// the loop: fade the very end into the very beginning
const loopFade = (b) => { const f = sec(.08); for (let i = 0; i < f; i++) { const g = i / f; b.L[i] *= g; b.R[i] *= g; b.L[N - 1 - i] *= g; b.R[N - 1 - i] *= g; } };

// balance: the voice leads; the score sits about 4 LU under it and ducks further while someone is talking
const VOX_LUFS = -17, MUSIC_LUFS = -20;
music.gain(db(MUSIC_LUFS - lufs(music)));
const voDry = narration();
// narration space: a short room and a tight slap give it a body without washing the words out; "now" and the last "notch" get an echo throw
const vox = bus().add(voDry, 0, 1);
vox.add(reverb(hp(voDry, 300), { room: .35, damp: .5, tail: .8, predelay: .018, highcut: 7000 }), 0, .1);
const throws = new Float32Array(N);
for (const [a, b] of [[P.hook3.words[1].t0, P.hook3.t1 + .05], [P.send.words[7].t0, P.send.t1 + .05]]) for (let i = sec(a); i < sec(b); i++) throws[i] = voDry[i];
vox.add(pingPong(throws, BEAT * .75, .45, { damp: 2600, lowcut: 400 }), 0, .26);
mute(vox, T0 - .04, T0 - .002);
for (let pass = 0; pass < 2; pass++) {   // set the level, hold the peaks 11 dB above it so the master limiter never has to grab a word
  const g = db(VOX_LUFS - lufs(vox)); vox.gain(g); for (let i = 0; i < N; i++) voDry[i] *= g;
  limit(vox, VOX_LUFS + 11, .003, .06);
}

// duck the music under the voice: mostly in the band where speech lives, so the kick and the air stay
// (the gate holds through the short pauses inside a sentence, so the bed does not bob up between words)
const talking = new Float32Array(N); let hold = 0;
for (let i = 0; i < N; i++) { if (Math.abs(voDry[i]) > .012) hold = sec(.32); talking[i] = hold-- > 0 ? 1 : 0; }
const presence = follow(talking, .04, .3);
const duck = (st, dbLow, dbMid, dbHigh) => st.map(x => { const [low, rest] = split(x, 220), [mid, high] = split(rest, 4500), y = new Float32Array(x.length);
  for (let i = 0; i < y.length; i++) { const p = presence[i]; y[i] = low[i] * db(dbLow * p) + mid[i] * db(dbMid * p) + high[i] * db(dbHigh * p); } return y; });
const musicD = duck(music, -1.5, -6.5, -3.5), fxD = duck(fx, 0, -3, -2);

const mix = bus().add(musicD).add(fxD).add(sfx).add(vox);
loopFade(mix);

// master: clear out the rumble no speaker here will play, gentle glue, then set the loudness and catch the peaks
{ const t = mix.map(x => hp(x, 34, .707)); mix.L = t.L; mix.R = t.R; }
compress(mix, { threshold: -13, ratio: 1.8, attack: .03, release: .2, knee: 8 });
const TARGET = -14, CEIL = -2;
let squeeze = { maxReductionDb: 0, at: 0 };
for (let pass = 0; pass < 4; pass++) { mix.gain(db(TARGET - lufs(mix))); const r = limit(mix, CEIL); if (r.maxReductionDb > squeeze.maxReductionDb) squeeze = r; }
const I = lufs(mix), pk = toDb(mix.peak());

fs.mkdirSync(path.dirname(OUT), { recursive: true });
writeWav(OUT, mix);
log(`soundtrack ${DURATION}s → ${path.relative(process.cwd(), OUT)}  |  ${I.toFixed(2)} LUFS integrated, sample peak ${pk.toFixed(2)} dBFS (limiter: at most ${squeeze.maxReductionDb.toFixed(1)} dB, at ${squeeze.at.toFixed(2)}s)  |  ${((Date.now() - t0) / 1000).toFixed(1)}s`);
const report = { music: musicD, fx: fxD, sfx, vox, drums, bass, chords, lead, pad: padW, shout: effect({ type: 'shout' }) };
for (const [name, st] of Object.entries(report)) log(`  ${name.padEnd(7)} ${lufs(st).toFixed(1).padStart(6)} LUFS  peak ${toDb(st.peak()).toFixed(1).padStart(6)} dBFS`);
if (STEMS) { fs.mkdirSync(STEMS, { recursive: true }); for (const [name, st] of Object.entries(Object.assign({ voDry: Stereo.from(voDry, 0, Math.SQRT1_2) }, report))) writeWav(path.join(STEMS, name + '.wav'), st, 16); }
