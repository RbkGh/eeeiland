// Renders icon variants to PNG with headless Chrome. Usage: node render-icons.js <outDir> [variant...]
const path = require('path');
const puppeteer = require(process.env.PUPPETEER_PATH);
const icon = require('./face.svg.js');
(async () => {
  const out = process.argv[2];
  const variants = process.argv.slice(3).length ? process.argv.slice(3) : ['gold', 'midnight', 'ghana'];
  const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true });
  const page = await browser.newPage();
  await page.setViewport({ width: 1024, height: 1024, deviceScaleFactor: 1 });
  for (const v of variants) {
    await page.setContent(`<html><body style="margin:0;background:transparent">${icon(v)}</body></html>`);
    await page.screenshot({ path: path.join(out, `icon-${v}.png`), omitBackground: true, clip: { x: 0, y: 0, width: 1024, height: 1024 } });
  }
  await browser.close();
})();
