// Builds the launch video: the soundtrack (build-audio.js) plus the picture (video.html, stepped frame by frame
// in headless Chrome by several workers at once), muxed to an H.264 + AAC MP4 at 1080x1920.
//
//   node render.js [out.mp4]                          the whole video → eeeiland-launch.mp4
//   node render.js stills <dir> 1 8 20.5              PNG stills at the given seconds
//   node render.js sheet <out.jpg> [from to step]     a contact sheet (default: one frame every 1.5 s)
//   node render.js sheet <out.jpg> at 4.4 4.5 4.6     a contact sheet of exactly these moments
//
// Needs ffmpeg on the PATH, Google Chrome, and puppeteer-core (`npm i puppeteer-core` anywhere, then point
// PUPPETEER_PATH at it if it is not resolvable from here).  Options, as environment variables:
//   FPS=60  WORKERS=8  CRF=23 (lower = bigger and sharper; 18 for a master)  KEEP=1 (keep build/frames)  SILENT=1 (picture only)  CHROME=/path/to/chrome
//   COLS=9  TILE=270 (contact sheet: columns, tile width in px)
const { spawn, spawnSync } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');
const puppeteer = require(process.env.PUPPETEER_PATH || 'puppeteer-core');

const HERE = __dirname, BUILD = path.join(HERE, 'build');
const CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const FPS = +process.env.FPS || require('./score.js').FPS;
const WORKERS = +process.env.WORKERS || Math.max(1, Math.min(8, os.cpus().length - 2));
const CRF = process.env.CRF || '23';
const W = 1080, H = 1920;

async function open() {
  const browser = await puppeteer.launch({ executablePath: CHROME, headless: true,
    args: ['--allow-file-access-from-files', '--force-color-profile=srgb', '--hide-scrollbars', '--autoplay-policy=no-user-gesture-required'] });
  const page = await browser.newPage();
  page.on('pageerror', e => { console.error('page error:', e.message); process.exitCode = 1; });
  await page.setViewport({ width: W, height: H, deviceScaleFactor: 1 });
  await page.goto('file://' + path.join(HERE, 'video.html') + '?render=1');
  await page.evaluate(() => document.fonts.ready);
  const cdp = await page.createCDPSession();
  const shoot = async (t, format, quality) => {
    await page.evaluate(s => window.renderAt(s), t);
    const { data } = await cdp.send('Page.captureScreenshot', { format, quality, clip: { x: 0, y: 0, width: W, height: H, scale: 1 }, captureBeyondViewport: false });
    return Buffer.from(data, 'base64');
  };
  return { browser, page, shoot };
}

const run = (cmd, args, opts = {}) => new Promise((resolve, reject) => {
  const p = spawn(cmd, args, Object.assign({ stdio: 'inherit' }, opts));
  p.on('error', reject); p.on('close', code => code ? reject(new Error(`${cmd} exited with ${code}`)) : resolve());
});

async function stills(dir, times, { label = false, format = 'png' } = {}) {
  fs.mkdirSync(dir, { recursive: true });
  const { browser, page, shoot } = await open();
  const files = [];
  for (const t of times) {
    if (label) await page.evaluate(s => {
      let el = document.getElementById('stamp');
      if (!el) { el = document.createElement('div'); el.id = 'stamp'; el.style.cssText = 'position:absolute;left:24px;top:24px;z-index:99;font:800 64px system-ui;color:#fff;background:#d6006c;padding:6px 20px;border-radius:14px'; document.getElementById('frame').appendChild(el); }
      el.textContent = s;
    }, t.toFixed(2));
    const file = path.join(dir, `still-${t.toFixed(3).padStart(7, '0')}.${format === 'png' ? 'png' : 'jpg'}`);
    fs.writeFileSync(file, await shoot(t, format, format === 'png' ? undefined : 92));
    files.push(file);
  }
  await browser.close();
  return files;
}

async function sheet(out, times) {
  const cols = +process.env.COLS || Math.min(9, times.length), width = +process.env.TILE || W / 4;
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'eeeiland-sheet-'));
  await stills(dir, times, { label: true, format: 'jpeg' });
  const rows = Math.ceil(times.length / cols);
  await run('ffmpeg', ['-y', '-loglevel', 'error', '-pattern_type', 'glob', '-i', path.join(dir, '*.jpg'), '-vf', `scale=${width}:-1,tile=${cols}x${rows}:padding=6:color=0x202020`, '-frames:v', '1', '-q:v', '3', out]);
  fs.rmSync(dir, { recursive: true });
  console.log(`contact sheet: ${times.length} frames → ${out}`);
}

async function video(out) {
  const duration = require('./score.js').DURATION, total = Math.round(duration * FPS), frames = path.join(BUILD, 'frames');
  fs.rmSync(frames, { recursive: true, force: true }); fs.mkdirSync(frames, { recursive: true });
  const started = Date.now();

  // sound first: it is quick, and a broken timeline should fail before minutes of rendering
  const wav = path.join(BUILD, 'soundtrack.wav');
  if (!process.env.SILENT) await run('node', [path.join(HERE, 'build-audio.js'), wav]);

  // picture: each worker takes every WORKERS-th frame, so they all finish together
  let done = 0;
  await Promise.all(Array.from({ length: WORKERS }, async (_, w) => {
    const { browser, shoot } = await open();
    for (let i = w; i < total; i += WORKERS) {
      fs.writeFileSync(path.join(frames, String(i).padStart(5, '0') + '.jpg'), await shoot(i / FPS, 'jpeg', 97));
      if (++done % 300 === 0) process.stderr.write(`  frame ${done}/${total}\n`);
    }
    await browser.close();
  }));
  console.log(`rendered ${total} frames at ${FPS} fps with ${WORKERS} workers in ${((Date.now() - started) / 1000).toFixed(0)}s`);

  // encode: Chrome's JPEGs are full-range BT.601; the video is tagged (and converted to) BT.709 video range
  const encoders = spawnSync('ffmpeg', ['-hide_banner', '-encoders'], { encoding: 'utf8' }).stdout || '';
  const aac = / aac_at /.test(encoders) ? ['-c:a', 'aac_at', '-b:a', '256k'] : ['-c:a', 'aac', '-b:a', '256k'];
  await run('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(frames, '%05d.jpg'),
    ...(process.env.SILENT ? [] : ['-i', wav]),
    '-vf', 'scale=in_color_matrix=bt601:in_range=pc:out_color_matrix=bt709:out_range=tv,format=yuv420p,setparams=range=tv:colorspace=bt709:color_primaries=bt709:color_trc=bt709',
    '-c:v', 'libx264', '-preset', 'slow', '-crf', CRF, '-profile:v', 'high', '-g', String(FPS * 2), '-x264-params', 'aq-mode=3:aq-strength=1.1',
    '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-color_range', 'tv',
    ...(process.env.SILENT ? [] : [...aac, '-ar', '48000']), '-movflags', '+faststart', out]);
  if (!process.env.KEEP) fs.rmSync(frames, { recursive: true, force: true });
  console.log(`${out}  ${(fs.statSync(out).size / 1e6).toFixed(1)} MB  (${((Date.now() - started) / 1000).toFixed(0)}s)`);
}

(async () => {
  const [mode, ...rest] = process.argv.slice(2);
  if (mode === 'stills') await stills(rest[0], rest.slice(1).map(Number));
  else if (mode === 'sheet') {
    let times = rest.slice(2).map(Number);
    if (rest[1] !== 'at') { times = []; for (let t = +(rest[1] || 0); t <= +(rest[2] || require('./score.js').DURATION) + 1e-6; t += +(rest[3] || 1.5)) times.push(+t.toFixed(3)); }
    await sheet(rest[0], times);
  }
  else await video(mode || path.join(HERE, 'eeeiland-launch.mp4'));
})().catch(e => { console.error(e); process.exit(1); });
