import { test, expect } from '@playwright/test'

// La presentación (/). La versión fija es la que ven quienes piden «reducir
// movimiento» o no tienen WebGL; la 3D se comprueba aparte, solo en Chrome.
const errores = (page) => { const e = []; page.on('pageerror', (x) => e.push(x.message)); return e }

test('la versión fija cuenta todo y lleva a la app', async ({ page }) => {
  const e = errores(page)
  await page.emulateMedia({ reducedMotion: 'reduce' }); await page.goto('/')
  await expect(page.locator('html')).toHaveClass(/plano/)
  await expect(page.getByRole('heading', { level: 1 })).toHaveText('Tu cabeza no es una agenda.')
  for (const t of ['Todo tu día, de un vistazo.', 'Dilo como te salga.', 'Encuentra el espacio.', 'Tú decides.', 'Aprende tus costumbres.', 'Te lo recuerda como un amigo.', 'Más en la vida.']) await expect(page.getByRole('heading', { name: t })).toBeVisible()
  await expect(page.locator('#trailer')).toBeVisible()
  await page.getByRole('button', { name: 'Agendar a las 12:30' }).click(); await expect(page.getByRole('status')).toHaveText('Listo. Quedó a las 12:30.')
  const ancho = await page.evaluate(() => [document.documentElement.scrollWidth, innerWidth]); expect(ancho[0]).toBeLessThanOrEqual(ancho[1])
  await page.getByRole('banner').getByRole('link', { name: 'Abrir Focus' }).click()
  await expect(page).toHaveURL(/\/app$/); await expect(page).toHaveTitle(/Agenda, tareas/)
  expect(e).toEqual([])
})

test('los enlaces viejos de la app siguen llegando a la app', async ({ page }) => {
  await page.goto('/?view=tasks'); await expect(page).toHaveURL(/\/app\?view=tasks/)
  await page.goto('/?confirmed=1'); await expect(page).toHaveURL(/\/app/)
})

test('el mundo 3D arranca y el tráiler responde a sus controles', async ({ page, browserName }, info) => {
  test.skip(browserName !== 'chromium' || info.project.use.reducedMotion === 'reduce', 'La versión 3D se prueba en Chrome de escritorio')
  // GitHub dibuja el 3D sin tarjeta gráfica: cada cuadro tarda y los clics necesitan más margen.
  test.setTimeout(180_000); const calma = { timeout: 45_000 }
  const e = errores(page)
  await page.goto('/?modo=3d'); await expect(page.locator('html')).toHaveClass(/listo/, { timeout: 60_000 })
  await expect(page.locator('#mundo')).toBeVisible()
  await page.getByRole('button', { name: 'Ver el tráiler', exact: true }).click(calma)
  await expect(page.locator('html')).toHaveClass(/en-cine/, calma)
  await expect(page.locator('#trailer')).toHaveJSProperty('muted', false)
  await expect.poll(() => page.evaluate(() => document.getElementById('trailer').currentTime), calma).toBeGreaterThan(0.2)
  await page.getByRole('button', { name: 'Pausar el tráiler' }).click(calma)
  await expect(page.locator('#trailer')).toHaveJSProperty('paused', true, calma)
  expect(e).toEqual([])
})

test('sin aceleración gráfica se lee la versión fija, no un 3D a saltos', async ({ page }) => {
  await page.addInitScript(() => {
    const pedir = HTMLCanvasElement.prototype.getContext
    HTMLCanvasElement.prototype.getContext = function (tipo, o) { return tipo === 'webgl2' && o?.failIfMajorPerformanceCaveat ? null : pedir.call(this, tipo, o) }
  })
  await page.goto('/'); await expect(page.locator('html')).toHaveClass(/plano/)
  await expect(page.getByRole('heading', { name: 'Más en la vida.' })).toBeVisible()
})
