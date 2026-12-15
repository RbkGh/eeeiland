// Renders video.html to MP4 (1080x1920, 30 fps) by stepping renderAt(t) in headless Chrome and piping
// JPEG frames into ffmpeg.  Usage:
//   PUPPETEER_PATH=…/puppeteer-core node render.js out.mp4            full video
//   PUPPETEER_PATH=…/puppeteer-core node render.js stills <dir> 1 8 20  PNG stills at the given seconds
const { spawn } = require('child_process');
const path = require('path');
const puppeteer = require(process.env.PUPPETEER_PATH || 'puppeteer-core');
const FPS = 30;
(async () => {
  const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    headless: true, args: ['--allow-file-access-from-files', '--force-color-profile=srgb'] });
  const page = await browser.newPage();
  await page.setViewport({ width: 1080, height: 1920, deviceScaleFactor: 1 });
  await page.goto('file://' + path.join(__dirname, 'video.html') + '?render=1');
  await page.evaluate(() => document.fonts.ready);
  const frame = await page.$('#frame');
  if (process.argv[2] === 'stills') {
    const dir = process.argv[3];
    for (const s of process.argv.slice(4).map(Number)) {
      await page.evaluate(t => window.renderAt(t), s);
      await frame.screenshot({ path: path.join(dir, `still-${String(s).padStart(5, '0')}.png`) });
    }
  } else {
    const out = process.argv[2];
    const duration = await page.evaluate(() => window.DURATION);
    const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS), '-i', '-',
      '-c:v', 'libx264', '-preset', 'slow', '-crf', '18', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', out], { stdio: ['pipe', 'inherit', 'inherit'] });
    const total = Math.round(duration * FPS);
    for (let i = 0; i < total; i++) {
      await page.evaluate(t => window.renderAt(t), i / FPS);
      const buf = await frame.screenshot({ type: 'jpeg', quality: 95 });
      if (!ff.stdin.write(buf)) await new Promise(r => ff.stdin.once('drain', r));
      if (i % 150 === 0) process.stderr.write(`frame ${i}/${total}\n`);
    }
    ff.stdin.end();
    await new Promise(r => ff.on('close', r));
  }
  await browser.close();
})();
