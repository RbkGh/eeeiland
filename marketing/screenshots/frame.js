// Frames the raw notch captures from the app's screenshot mode as slices of a Mac desktop.
//   PUPPETEER_PATH=<dir>/node_modules/puppeteer-core node frame.js <captures-dir> [out-dir]
// Captures are 1360x560 PNGs (680x280 pt at 2x) of the transparent notch panel, made by
// `EEEILAND_SCREENSHOTS=<dir> build/Eeeiland.app/Contents/MacOS/Eeeiland` (see scripts/screenshots.sh).
const path = require('path'), fs = require('fs');
const puppeteer = require(process.env.PUPPETEER_PATH || 'puppeteer-core');
const [src, out = __dirname] = process.argv.slice(2);

// name -> [visible height of the capture in px at 2x, desktop width in px]
const SHOTS = {
  'home': [400, 2400], 'music-expanded': [380, 2400], 'calendar-expanded': [410, 2400],
  'music-compact': [76, 1800], 'airpods': [76, 1800], 'charging': [76, 1800], 'focus': [76, 1800], 'time-to-leave': [76, 1800],
};
const MENU = 48, PAD = 36;   // menu bar height and space below the island, in px

const page = (img, h, w) => `<!doctype html><html><body style="margin:0">
<div id="f" style="position:relative;width:${w}px;height:${h + PAD}px;overflow:hidden;font-family:-apple-system,'SF Pro Text',sans-serif;
  background:radial-gradient(120% 140% at 15% 0%,#ff7ab8 0%,rgba(255,122,184,0) 45%),radial-gradient(120% 160% at 90% 10%,#3d7bff 0%,rgba(61,123,255,0) 50%),linear-gradient(160deg,#5b3df5,#2a1670 60%,#140b3a)">
  <div style="position:absolute;inset:0 0 auto 0;height:${MENU}px;background:rgba(20,10,50,.32);backdrop-filter:blur(30px);
    display:flex;align-items:center;justify-content:space-between;padding:0 28px;color:rgba(255,255,255,.92);font-size:26px;font-weight:600">
    <div style="display:flex;gap:34px;align-items:center"><span style="font-size:30px">●</span><span>Finder</span><span style="font-weight:400">File</span><span style="font-weight:400">Edit</span><span style="font-weight:400">View</span></div>
    <div style="display:flex;gap:30px;font-weight:500"><span>Thu 17 Dec</span></div>
  </div>
  <img src="${img}" style="position:absolute;top:0;left:50%;transform:translateX(-50%);width:1360px;height:560px">
</div></body></html>`;

(async () => {
  const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true });
  const tab = await browser.newPage();
  for (const [name, [h, w]] of Object.entries(SHOTS)) {
    const file = path.join(src, name + '.png');
    if (!fs.existsSync(file)) { console.log('missing', name); continue; }
    await tab.setViewport({ width: w, height: h + PAD, deviceScaleFactor: 1 });
    const data = 'data:image/png;base64,' + fs.readFileSync(file).toString('base64');
    await tab.setContent(page(data, h, w), { waitUntil: 'load' });
    await (await tab.$('#f')).screenshot({ path: path.join(out, name + '.png') });
    console.log('framed', name);
  }
  await browser.close();
})();
