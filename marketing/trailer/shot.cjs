// Captura cuadros sueltos para revisar: node shot.cjs <carpeta> 1.5 6 12 ...
const { chromium } = require('playwright');
const { pathToFileURL } = require('node:url');
const path = require('node:path');
(async () => {
  const [dir, ...times] = process.argv.slice(2);
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1920, height: 1080 }, deviceScaleFactor: 1 });
  page.on('console', (m) => { if (m.type() === 'error') console.log('console:', m.text()); });
  page.on('pageerror', (e) => console.log('error:', e.message));
  await page.goto(pathToFileURL(path.join(__dirname, 'trailer.html')).href + '?render=1');
  await page.evaluate(() => document.fonts.ready);
  for (const t of times) {
    await page.evaluate((t) => window.seek(t), parseFloat(t));
    await page.screenshot({ path: path.join(dir, `t${String(t).padStart(5, '0')}.png`) });
  }
  await browser.close();
})();
