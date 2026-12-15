// Tiny dependency-free audio toolkit for build-audio.js: oscillators, filters, envelopes, reverb, delay,
// dynamics, a BS.1770 loudness meter and WAV I/O. Everything is offline and deterministic (seeded noise).
'use strict';
const fs = require('fs');
const { execFileSync } = require('child_process');

const SR = 48000;
const TAU = Math.PI * 2;
const db = d => Math.pow(10, d / 20);
const toDb = x => 20 * Math.log10(Math.max(x, 1e-12));
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const lerp = (a, b, p) => a + (b - a) * p;
const midi = n => 440 * Math.pow(2, (n - 69) / 12);
const sec = s => Math.max(0, Math.round(s * SR));

// mulberry32: deterministic noise so every build is bit-identical
function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6D2B79F5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
function noise(n, seed) { const r = rng(seed), y = new Float32Array(n); for (let i = 0; i < n; i++) y[i] = r() * 2 - 1; return y; }

// ---------------------------------------------------------------- buffers
class Stereo {
  constructor(n) { this.L = new Float32Array(n); this.R = new Float32Array(n); }
  get length() { return this.L.length; }
  static from(mono, pan = 0, gain = 1) { // equal-power pan, -1 left … +1 right
    const s = new Stereo(mono.length), a = (pan + 1) * Math.PI / 4, gl = Math.cos(a) * gain, gr = Math.sin(a) * gain;
    for (let i = 0; i < mono.length; i++) { s.L[i] = mono[i] * gl; s.R[i] = mono[i] * gr; }
    return s;
  }
  // add `src` (mono Float32Array or Stereo) at time t (seconds)
  add(src, t = 0, gain = 1, pan = 0) {
    const o = Math.round(t * SR);
    if (src instanceof Stereo) {
      const n = Math.min(src.length, this.length - o);
      for (let i = Math.max(0, -o); i < n; i++) { this.L[o + i] += src.L[i] * gain; this.R[o + i] += src.R[i] * gain; }
    } else {
      const a = (pan + 1) * Math.PI / 4, gl = Math.cos(a) * gain * Math.SQRT2, gr = Math.sin(a) * gain * Math.SQRT2;
      const n = Math.min(src.length, this.length - o);
      for (let i = Math.max(0, -o); i < n; i++) { this.L[o + i] += src[i] * gl; this.R[o + i] += src[i] * gr; }
    }
    return this;
  }
  gain(g) { for (let i = 0; i < this.length; i++) { this.L[i] *= g; this.R[i] *= g; } return this; }
  mulEnv(env) { for (let i = 0; i < this.length; i++) { this.L[i] *= env[i]; this.R[i] *= env[i]; } return this; }
  map(fn) { const s = new Stereo(0); s.L = fn(this.L, 0); s.R = fn(this.R, 1); return s; }
  mono() { const m = new Float32Array(this.length); for (let i = 0; i < m.length; i++) m[i] = (this.L[i] + this.R[i]) * .5; return m; }
  peak() { let p = 0; for (let i = 0; i < this.length; i++) { const a = Math.abs(this.L[i]), b = Math.abs(this.R[i]); if (a > p) p = a; if (b > p) p = b; } return p; }
  clone() { const s = new Stereo(0); s.L = this.L.slice(); s.R = this.R.slice(); return s; }
}

// ---------------------------------------------------------------- envelopes
// exponential decay with a short linear attack
function decayEnv(n, tau, attack = 0.002) {
  const e = new Float32Array(n), a = Math.max(1, sec(attack));
  for (let i = 0; i < n; i++) e[i] = Math.min(1, i / a) * Math.exp(-i / (tau * SR));
  return e;
}
// attack / hold / release (cosine ramps), all in seconds
function ahr(n, attack, release) {
  const e = new Float32Array(n), a = Math.max(1, sec(attack)), r = Math.max(1, sec(release));
  for (let i = 0; i < n; i++) {
    let v = 1;
    if (i < a) v = .5 - .5 * Math.cos(Math.PI * i / a);
    if (i > n - r) v *= .5 - .5 * Math.cos(Math.PI * (n - i) / r);
    e[i] = v;
  }
  return e;
}
function fadeEdges(x, fin = 0.002, fout = 0.004) {
  const a = sec(fin), r = sec(fout), n = x.length;
  for (let i = 0; i < a && i < n; i++) x[i] *= i / a;
  for (let i = 0; i < r && i < n; i++) x[n - 1 - i] *= i / r;
  return x;
}

// ---------------------------------------------------------------- oscillators
// freq may be a number or a function of time (s) → Hz
function osc(n, freq, shape = 'sine', phase0 = 0) {
  const y = new Float32Array(n), f = typeof freq === 'function' ? freq : () => freq;
  let ph = phase0;
  for (let i = 0; i < n; i++) {
    const dt = f(i / SR) / SR;
    if (shape === 'sine') y[i] = Math.sin(TAU * ph);
    else if (shape === 'tri') y[i] = 4 * Math.abs(ph - Math.floor(ph + .5)) - 1;
    else if (shape === 'saw') y[i] = 2 * ph - 1 - blep(ph, dt);
    else if (shape === 'square') y[i] = (ph < .5 ? 1 : -1) + blep(ph, dt) - blep((ph + .5) % 1, dt);
    ph += dt; ph -= Math.floor(ph);
  }
  return y;
}
function blep(t, dt) { // polyBLEP residual: tames aliasing of naive saw/square edges
  if (t < dt) { t /= dt; return t + t - t * t - 1; }
  if (t > 1 - dt) { t = (t - 1) / dt; return t * t + t + t + 1; }
  return 0;
}
// two-operator FM: carrier f, modulator f*ratio, index(t)
function fm(n, f, ratio, index, phase0 = 0) {
  const y = new Float32Array(n), ix = typeof index === 'function' ? index : () => index;
  for (let i = 0; i < n; i++) { const t = i / SR; y[i] = Math.sin(TAU * f * t + phase0 + ix(t) * Math.sin(TAU * f * ratio * t)); }
  return y;
}

// ---------------------------------------------------------------- filters
// RBJ cookbook biquads
function coef(type, f, Q = Math.SQRT1_2, gainDb = 0) {
  const w = TAU * clamp(f, 5, SR * .49) / SR, c = Math.cos(w), s = Math.sin(w), al = s / (2 * Q), A = Math.pow(10, gainDb / 40);
  let b0, b1, b2, a0, a1, a2;
  switch (type) {
    case 'lp': b0 = (1 - c) / 2; b1 = 1 - c; b2 = b0; a0 = 1 + al; a1 = -2 * c; a2 = 1 - al; break;
    case 'hp': b0 = (1 + c) / 2; b1 = -(1 + c); b2 = b0; a0 = 1 + al; a1 = -2 * c; a2 = 1 - al; break;
    case 'bp': b0 = al; b1 = 0; b2 = -al; a0 = 1 + al; a1 = -2 * c; a2 = 1 - al; break;
    case 'peak': b0 = 1 + al * A; b1 = -2 * c; b2 = 1 - al * A; a0 = 1 + al / A; a1 = -2 * c; a2 = 1 - al / A; break;
    case 'loshelf': { const q = 2 * Math.sqrt(A) * al; b0 = A * ((A + 1) - (A - 1) * c + q); b1 = 2 * A * ((A - 1) - (A + 1) * c); b2 = A * ((A + 1) - (A - 1) * c - q);
      a0 = (A + 1) + (A - 1) * c + q; a1 = -2 * ((A - 1) + (A + 1) * c); a2 = (A + 1) + (A - 1) * c - q; break; }
    case 'hishelf': { const q = 2 * Math.sqrt(A) * al; b0 = A * ((A + 1) + (A - 1) * c + q); b1 = -2 * A * ((A - 1) + (A + 1) * c); b2 = A * ((A + 1) + (A - 1) * c - q);
      a0 = (A + 1) - (A - 1) * c + q; a1 = 2 * ((A - 1) - (A + 1) * c); a2 = (A + 1) - (A - 1) * c - q; break; }
    default: throw new Error('filter type ' + type);
  }
  return [b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0];
}
function biquad(x, type, f, Q, gainDb) {
  const [b0, b1, b2, a1, a2] = Array.isArray(type) ? type : coef(type, f, Q, gainDb);
  const y = new Float32Array(x.length);
  let z1 = 0, z2 = 0;
  for (let i = 0; i < x.length; i++) { const v = x[i], o = b0 * v + z1; z1 = b1 * v - a1 * o + z2; z2 = b2 * v - a2 * o; y[i] = o; }
  return y;
}
const lp = (x, f, Q) => biquad(x, 'lp', f, Q);
const hp = (x, f, Q) => biquad(x, 'hp', f, Q);
const bp = (x, f, Q = 1) => biquad(x, 'bp', f, Q);
const peak = (x, f, g, Q = 1) => biquad(x, 'peak', f, Q, g);
// state-variable filter (Zavalishin TPT) with a per-sample cutoff: cutoff(t)→Hz or number
function svf(x, cutoff, Q = .707, mode = 'lp') {
  const y = new Float32Array(x.length), fc = typeof cutoff === 'function' ? cutoff : null, k = 1 / Q;
  let ic1 = 0, ic2 = 0, g = Math.tan(Math.PI * clamp(fc ? fc(0) : cutoff, 10, SR * .45) / SR);
  for (let i = 0; i < x.length; i++) {
    if (fc && (i & 15) === 0) g = Math.tan(Math.PI * clamp(fc(i / SR), 10, SR * .45) / SR);
    const a1 = 1 / (1 + g * (g + k)), a2 = g * a1, a3 = g * a2, v3 = x[i] - ic2;
    const v1 = a1 * ic1 + a2 * v3, v2 = ic2 + a2 * ic1 + a3 * v3;
    ic1 = 2 * v1 - ic1; ic2 = 2 * v2 - ic2;
    y[i] = mode === 'lp' ? v2 : mode === 'bp' ? v1 : x[i] - k * v1 - v2;
  }
  return y;
}
function onePole(x, f) { const a = Math.exp(-TAU * f / SR), y = new Float32Array(x.length); let z = 0; for (let i = 0; i < x.length; i++) { z = x[i] * (1 - a) + z * a; y[i] = z; } return y; }

// ---------------------------------------------------------------- shaping
function sat(x, drive = 1) { const y = new Float32Array(x.length), n = Math.tanh(drive); for (let i = 0; i < x.length; i++) y[i] = Math.tanh(x[i] * drive) / n; return y; }
function mul(x, e, g = 1) { const y = new Float32Array(x.length); for (let i = 0; i < x.length; i++) y[i] = x[i] * (typeof e === 'number' ? e : e[i]) * g; return y; }
function sum(...xs) { const n = Math.max(...xs.map(x => x.length)), y = new Float32Array(n); for (const x of xs) for (let i = 0; i < x.length; i++) y[i] += x[i]; return y; }
function normalize(x, peakTo = 1) { let p = 0; for (let i = 0; i < x.length; i++) p = Math.max(p, Math.abs(x[i])); if (p > 0) { const g = peakTo / p; for (let i = 0; i < x.length; i++) x[i] *= g; } return x; }
function rms(x, a = 0, b = x.length) { let s = 0; for (let i = a; i < b; i++) s += x[i] * x[i]; return Math.sqrt(s / Math.max(1, b - a)); }
// variable-speed playback (pitch + time together), 4-point Hermite interpolation; rate(t_out)→ratio
function varispeed(x, rate) {
  const r = typeof rate === 'function' ? rate : () => rate, out = [];
  let pos = 0;
  while (pos < x.length - 1) {
    const i = Math.floor(pos), f = pos - i;
    const xm = x[Math.max(0, i - 1)], x0 = x[i], x1 = x[Math.min(x.length - 1, i + 1)], x2 = x[Math.min(x.length - 1, i + 2)];
    const c1 = .5 * (x1 - xm), c2 = xm - 2.5 * x0 + 2 * x1 - .5 * x2, c3 = .5 * (x2 - xm) + 1.5 * (x0 - x1);
    out.push(((c3 * f + c2) * f + c1) * f + x0);
    pos += r(out.length / SR);
  }
  return Float32Array.from(out);
}

// time-stretch without changing pitch (WSOLA): overlap-add 40 ms frames, each picked where it lines up best
// with the one before it. Good for sustained vowels.
function stretch(x, factor) {
  const F = sec(.04), H = F >> 1, S = sec(.012), n = Math.round(x.length * factor), y = new Float32Array(n + F);
  let last = 0;
  for (let k = 0; k * H < n; k++) {
    const ideal = Math.round(k * H / factor); let best = Math.min(ideal, x.length - 1);
    if (k > 0) {
      const target = last + H; let top = -Infinity;
      for (let d = -S; d <= S; d += 2) {
        const p = ideal + d; if (p < 0 || p + F >= x.length || target + F >= x.length) continue;
        let c = 0; for (let i = 0; i < F; i += 3) c += x[p + i] * x[target + i];
        if (c > top) { top = c; best = p; }
      }
    }
    for (let i = 0; i < F; i++) y[k * H + i] += (best + i < x.length ? x[best + i] : 0) * (.5 - .5 * Math.cos(TAU * i / F));
    last = best;
  }
  return y.slice(0, n);
}

// ---------------------------------------------------------------- time effects
// Freeverb (Schroeder/Moorer): 8 damped combs + 4 allpasses per channel
function reverb(input, { room = .8, damp = .35, width = 1, predelay = 0, lowcut = 180, highcut = 9000, tail = 2.5 } = {}) {
  const inL = input instanceof Stereo ? input.L : input, inR = input instanceof Stereo ? input.R : input;
  const n = inL.length + sec(tail), k = SR / 44100, pd = sec(predelay);
  const combs = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617], alls = [556, 441, 341, 225];
  const fb = .7 + .28 * room, d1 = damp * .4, d2 = 1 - d1;
  const run = (x, spread) => {
    const out = new Float32Array(n);
    const pre = hp(lp(x, highcut), lowcut);
    for (const c of combs) {
      const len = Math.round((c + spread) * k), buf = new Float32Array(len); let idx = 0, store = 0;
      for (let i = 0; i < n; i++) {
        const v = buf[idx]; store = v * d2 + store * d1;
        const j = i - pd; buf[idx] = (j >= 0 && j < pre.length ? pre[j] * .015 : 0) + store * fb;
        out[i] += v; if (++idx >= len) idx = 0;
      }
    }
    for (const a of alls) {
      const len = Math.round((a + spread) * k), buf = new Float32Array(len); let idx = 0;
      for (let i = 0; i < n; i++) { const b = buf[idx], v = out[i]; out[i] = b - v; buf[idx] = v + b * .5; if (++idx >= len) idx = 0; }
    }
    return out;
  };
  const a = run(inL, 0), b = run(inR, 23), s = new Stereo(n), w1 = width / 2 + .5, w2 = (1 - width) / 2;
  for (let i = 0; i < n; i++) { s.L[i] = a[i] * w1 + b[i] * w2; s.R[i] = b[i] * w1 + a[i] * w2; }
  return s;
}
// ping-pong delay with a damped feedback path; returns the wet signal only (first echo left, second right, …)
function pingPong(input, time, feedback = .4, { damp = 3500, tail = 3, lowcut = 250 } = {}) {
  const src = hp(input instanceof Stereo ? input.mono() : input, lowcut), n = src.length + sec(tail), d = sec(time), s = new Stereo(n);
  const a = Math.exp(-TAU * damp / SR); let zl = 0, zr = 0;
  for (let i = d; i < n; i++) {
    const dry = i - d < src.length ? src[i - d] : 0;
    zl = (dry + s.R[i - d] * feedback) * (1 - a) + zl * a;   // left tap: the dry signal plus what came back from the right
    zr = (s.L[i - d] * feedback) * (1 - a) + zr * a;         // right tap: what the left tap played one delay ago
    s.L[i] = zl; s.R[i] = zr;
  }
  return s;
}
// chorus/ensemble: two modulated taps per channel
function chorus(st, depth = .0035, rate = .6, mix = .5) {
  const n = st.length, out = new Stereo(n), base = sec(.012);
  for (const [ch, ph] of [['L', 0], ['R', Math.PI / 2]]) {
    const x = st[ch], y = out[ch];
    for (let i = 0; i < n; i++) {
      const dly = base + depth * SR * (1 + Math.sin(TAU * rate * i / SR + ph)) * .5, p = i - dly;
      if (p < 1) { y[i] = x[i]; continue; }
      const j = Math.floor(p), f = p - j;
      y[i] = x[i] * (1 - mix * .5) + (x[j] * (1 - f) + x[j + 1] * f) * mix;
    }
  }
  return out;
}

// ---------------------------------------------------------------- dynamics
// envelope follower (peak, attack/release in s) → linear envelope
function follow(x, attack, release) {
  const e = new Float32Array(x.length), a = Math.exp(-1 / (attack * SR)), r = Math.exp(-1 / (release * SR)); let z = 0;
  for (let i = 0; i < x.length; i++) { const v = Math.abs(x[i]); z = v > z ? v + (z - v) * a : v + (z - v) * r; e[i] = z; }
  return e;
}
// feed-forward compressor; `key` (mono) may differ from the signal for side-chaining. Returns the gain curve.
function compGain(key, { threshold = -18, ratio = 3, attack = .008, release = .12, knee = 6 } = {}) {
  const env = follow(key, attack, release), g = new Float32Array(key.length);
  for (let i = 0; i < g.length; i++) {
    const over = toDb(env[i]) - threshold;
    let red = 0;
    if (over > knee / 2) red = over * (1 - 1 / ratio);
    else if (over > -knee / 2) red = (1 - 1 / ratio) * Math.pow(over + knee / 2, 2) / (2 * knee);
    g[i] = db(-red);
  }
  return g;
}
function compress(st, opts = {}) {
  const key = st.mono(), g = compGain(key, opts), mk = db(opts.makeup || 0);
  for (let i = 0; i < st.length; i++) { st.L[i] *= g[i] * mk; st.R[i] *= g[i] * mk; }
  return st;
}
// look-ahead brickwall limiter (offline, zero latency): never exceeds `ceiling` at sample peaks
function limit(st, ceilingDb = -1.5, lookahead = .004, release = .09) {
  const n = st.length, c = db(ceilingDb), la = sec(lookahead), need = new Float32Array(n);
  const rel = 1 - Math.exp(-1 / (release * SR));
  let g = 1;
  for (let i = 0; i < n; i++) {
    const p = Math.max(Math.abs(st.L[i]), Math.abs(st.R[i])), t = p > c ? c / p : 1;
    g = Math.min(t, g + (1 - g) * rel); need[i] = g;
  }
  // sliding minimum over ±la, then a moving average of the same width (smooth attack, still ≤ need at the peak)
  const mn = new Float32Array(n), dq = new Int32Array(n); let h = 0, tl = 0;
  for (let i = 0, j = 0; i < n; i++) {
    for (; j < n && j <= i + la; j++) { while (tl > h && need[dq[tl - 1]] >= need[j]) tl--; dq[tl++] = j; }
    while (dq[h] < i - la) h++;
    mn[i] = need[dq[h]];
  }
  const half = la >> 1; let acc = 0, maxRed = 0, at = 0;
  const pre = new Float64Array(n + 1); for (let i = 0; i < n; i++) pre[i + 1] = pre[i] + mn[i];
  for (let i = 0; i < n; i++) {
    const a = Math.max(0, i - half), b = Math.min(n, i + half + 1); acc = (pre[b] - pre[a]) / (b - a);
    st.L[i] *= acc; st.R[i] *= acc; if (1 - acc > maxRed) { maxRed = 1 - acc; at = i; }
  }
  return { st, maxReductionDb: -toDb(1 - maxRed), at: at / SR };
}
// Linkwitz-Riley 4th-order split at f → [low, high] (sums back flat in magnitude)
function split(x, f) {
  const l = biquad(biquad(x, 'lp', f, Math.SQRT1_2), 'lp', f, Math.SQRT1_2), h = biquad(biquad(x, 'hp', f, Math.SQRT1_2), 'hp', f, Math.SQRT1_2);
  return [l, h];
}

// ---------------------------------------------------------------- loudness (ITU-R BS.1770-4)
function lufs(st) {
  const kw = x => biquad(biquad(x, [1.53512485958697, -2.69169618940638, 1.19839281085285, -1.69065929318241, 0.73248077421585]),
    [1, -2, 1, -1.99004745483398, 0.99007225036621]);
  const L = kw(st.L), R = kw(st.R), blk = sec(.4), hop = sec(.1), z = [];
  for (let s = 0; s + blk <= L.length; s += hop) { let a = 0; for (let i = s; i < s + blk; i++) a += L[i] * L[i] + R[i] * R[i]; z.push(a / blk); }
  const lk = e => -0.691 + 10 * Math.log10(Math.max(e, 1e-12));
  let g1 = z.filter(e => lk(e) > -70); if (!g1.length) return -Infinity;
  const rel = lk(g1.reduce((a, b) => a + b, 0) / g1.length) - 10;
  const g2 = g1.filter(e => lk(e) > rel);
  return lk(g2.reduce((a, b) => a + b, 0) / g2.length);
}

// ---------------------------------------------------------------- I/O
function writeWav(path, st, bits = 24) {
  const n = st.length, bps = bits / 8, buf = Buffer.alloc(44 + n * 2 * bps);
  buf.write('RIFF', 0); buf.writeUInt32LE(36 + n * 2 * bps, 4); buf.write('WAVEfmt ', 8); buf.writeUInt32LE(16, 16);
  buf.writeUInt16LE(1, 20); buf.writeUInt16LE(2, 22); buf.writeUInt32LE(SR, 24); buf.writeUInt32LE(SR * 2 * bps, 28);
  buf.writeUInt16LE(2 * bps, 32); buf.writeUInt16LE(bits, 34); buf.write('data', 36); buf.writeUInt32LE(n * 2 * bps, 40);
  const max = Math.pow(2, bits - 1) - 1; let o = 44;
  for (let i = 0; i < n; i++) for (const ch of [st.L, st.R]) {
    const v = Math.round(clamp(ch[i], -1, 1) * max);
    if (bits === 16) buf.writeInt16LE(v, o); else buf.writeIntLE(v, o, 3);
    o += bps;
  }
  fs.writeFileSync(path, buf);
}
// decode any audio file to mono float at SR through ffmpeg, with an optional filter chain
function readAudio(path, filters = '') {
  const args = ['-v', 'error', '-i', path, '-af', `aresample=${SR}:filter_size=64${filters ? ',' + filters : ''}`, '-ac', '1', '-f', 'f32le', '-'];
  const raw = execFileSync('ffmpeg', args, { maxBuffer: 1 << 30 });
  return new Float32Array(raw.buffer, raw.byteOffset, raw.byteLength >> 2).slice();
}

module.exports = { SR, TAU, db, toDb, clamp, lerp, midi, sec, rng, noise, Stereo, decayEnv, ahr, fadeEdges, osc, fm, coef, biquad, lp, hp, bp, peak, svf, onePole,
  sat, mul, sum, normalize, rms, varispeed, stretch, reverb, pingPong, chorus, follow, compGain, compress, limit, split, lufs, writeWav, readAudio };
