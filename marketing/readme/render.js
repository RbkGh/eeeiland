// Renders the README artwork from the app's own notch captures (marketing/readme/raw, made by
// scripts/screenshots.sh): the hero banner, the social preview and the feature cards.
//   PUPPETEER_PATH=<dir>/node_modules/puppeteer-core node marketing/readme/render.js
// The captures are transparent 1360x560 PNGs (680x280 pt at 2x) holding only the island, drawn by
// the app from demo data; every backdrop here is generated.
const fs = require('fs'), path = require('path');
const puppeteer = require(process.env.PUPPETEER_PATH || 'puppeteer-core');
const DIR = __dirname, RAW = path.join(DIR, 'raw');
const uri = (f, type = 'image/png') => `data:${type};base64,${fs.readFileSync(f).toString('base64')}`;
const raw = n => uri(path.join(RAW, n + '.png'));
const ICON = uri(path.join(DIR, '../icon/icon-1024.png'));
const FONT = `-apple-system,'SF Pro Display','Helvetica Neue',sans-serif`;

// A MacBook screen's top edge: black bezel, the camera notch, and an island hanging from it.
// `w` is the screen width in CSS px; `scale` sizes the island (1 = 680 pt capture at 1 CSS px per pt).
const screenTop = ({ w, h, img, scale, wall, radius = 26 }) => `
  <div style="position:relative;width:${w}px;height:${h}px;border-radius:${radius}px ${radius}px 0 0;overflow:hidden;-webkit-mask-image:linear-gradient(#000 55%,transparent 98%);
    background:#050508;padding:${10 * scale}px ${10 * scale}px 0;box-sizing:border-box">
    <div style="position:relative;width:100%;height:100%;border-radius:${(radius - 8)}px ${(radius - 8)}px 0 0;overflow:hidden;background:${wall}">
      <div style="position:absolute;inset:0 0 auto 0;height:${24 * scale}px;background:rgba(8,6,24,.28);backdrop-filter:blur(12px)"></div>
      <img src="${img}" style="position:absolute;top:0;left:50%;width:${680 * scale}px;height:${280 * scale}px;transform:translateX(-50%);
        filter:drop-shadow(0 ${14 * scale}px ${30 * scale}px rgba(0,0,0,.55))">
    </div>
  </div>`;

const WALL = `radial-gradient(90% 120% at 12% 0%,#ff7ab8 0%,rgba(255,122,184,0) 55%),radial-gradient(90% 140% at 92% 0%,#3d7bff 0%,rgba(61,123,255,0) 55%),linear-gradient(170deg,#6a4cff,#2a1670 70%,#140b3a)`;

function hero() {
  return `<div id="shot" style="position:relative;width:1280px;height:640px;overflow:hidden;font-family:${FONT};color:#fff;
    background:radial-gradient(60% 70% at 50% 100%,rgba(106,76,255,.55),rgba(106,76,255,0) 70%),radial-gradient(40% 50% at 8% 90%,rgba(255,122,184,.35),rgba(255,122,184,0) 70%),radial-gradient(40% 50% at 95% 85%,rgba(61,123,255,.35),rgba(61,123,255,0) 70%),#07061a">
    <div style="position:absolute;left:50%;top:34px;transform:translateX(-50%)">${screenTop({ w: 1060, h: 300, img: raw('home'), scale: 1.12, wall: WALL })}</div>
    <div style="position:absolute;left:0;right:0;top:362px;display:flex;flex-direction:column;align-items:center">
      <div style="display:flex;align-items:center;gap:26px">
        <img src="${ICON}" style="width:116px;height:116px;filter:drop-shadow(0 14px 30px rgba(106,76,255,.6))">
        <div style="font-size:112px;font-weight:900;letter-spacing:-3px;line-height:1">Eeeiland</div>
      </div>
      <div style="margin-top:18px;font-size:34px;font-weight:600;color:rgba(255,255,255,.9)">The Dynamic Island for your Mac's notch</div>
      <div style="margin-top:22px;display:flex;gap:12px;font-size:20px;font-weight:700">
        ${['Free', 'Open source', 'No account', 'Made in Ghana 🇬🇭'].map(t => `<span style="padding:9px 18px;border-radius:99px;background:rgba(255,255,255,.1);border:1px solid rgba(255,255,255,.18)">${t}</span>`).join('')}
      </div>
    </div>
  </div>`;
}

const CARDS = [
  ['now-playing', 'music-expanded', .74, 'Now Playing', 'Artwork, scrubber and controls. Swipe to skip.', '#ff4f9a'],
  ['meetings', 'calendar-expanded', .74, 'Never late again', 'Your next meeting, with a one-click Join.', '#ff9f0a'],
  ['waveform', 'music-compact', 1.02, 'Live waveform', 'Your music, dancing around the notch.', '#b14cff'],
  ['airpods', 'airpods', 1.02, 'AirPods battery', 'Left and right, the moment they connect.', '#14b8a6'],
  ['charging', 'charging', 1.02, 'Charging', 'Plug in and see your level at a glance.', '#22c55e'],
  ['time-to-leave', 'time-to-leave', 1.02, 'Time to leave', 'Alerts based on real travel time.', '#f97316'],
  ['focus', 'focus', 1.02, 'Focus', 'Know when Work or Do Not Disturb turns on.', '#3b82f6'],
  ['open-source', null, 0, 'Free & open source', 'No account. No subscription. No telemetry.', '#6a4cff'],
];
function card([, capture, scale, title, sub, tint]) {
  const wall = `radial-gradient(120% 120% at 20% 0%,${tint} 0%,rgba(0,0,0,0) 65%),linear-gradient(165deg,${tint}55,#120c30 75%)`;
  const top = capture
    ? `<div style="position:absolute;left:24px;right:24px;top:22px">${screenTop({ w: 552, h: 206, img: raw(capture), scale, wall, radius: 20 })}</div>`
    : `<div style="position:absolute;left:0;right:0;top:34px;display:flex;justify-content:center"><img src="${ICON}" style="width:178px;height:178px;filter:drop-shadow(0 18px 36px ${tint}aa)"></div>`;
  return `<div id="shot" style="position:relative;width:600px;height:360px;border-radius:30px;overflow:hidden;font-family:${FONT};color:#fff;
      background:linear-gradient(160deg,${tint}38,#0d0a26 60%),#0d0a26;box-shadow:inset 0 0 0 1px rgba(255,255,255,.1)">
    ${top}
    <div style="position:absolute;left:34px;right:30px;bottom:30px">
      <div style="font-size:36px;font-weight:800;letter-spacing:-.5px">${title}</div>
      <div style="margin-top:6px;font-size:21px;font-weight:500;color:rgba(255,255,255,.72)">${sub}</div>
    </div>
  </div>`;
}

(async () => {
  const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true });
  const tab = await browser.newPage();
  const shoot = async (html, w, h, dsf, file, opts = {}) => {
    await tab.setViewport({ width: w, height: h, deviceScaleFactor: dsf });
    await tab.setContent(`<!doctype html><meta charset="utf-8"><body style="margin:0;background:transparent">${html}</body>`, { waitUntil: 'load' });
    await (await tab.$('#shot')).screenshot({ path: path.join(DIR, file), omitBackground: true, ...opts });
    console.log('rendered', file);
  };
  await shoot(hero(), 1280, 640, 2, 'hero.jpg', { type: 'jpeg', quality: 90 });
  await shoot(hero(), 1280, 640, 1, 'social-preview.jpg', { type: 'jpeg', quality: 92 });
  for (const c of CARDS) await shoot(card(c), 600, 360, 2, `card-${c[0]}.png`);
  await browser.close();
})();
