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
  test.setTimeout(90_000)
  const e = errores(page)
  await page.goto('/?modo=3d'); await expect(page.locator('html')).toHaveClass(/listo/, { timeout: 60_000 })
  await expect(page.locator('#mundo')).toBeVisible()
  await page.getByRole('button', { name: 'Ver el tráiler', exact: true }).click()
  await expect(page.locator('html')).toHaveClass(/en-cine/, { timeout: 20_000 })
  await expect(page.locator('#trailer')).toHaveJSProperty('muted', false)
  await expect.poll(() => page.evaluate(() => document.getElementById('trailer').currentTime), { timeout: 20_000 }).toBeGreaterThan(0.2)
  await page.getByRole('button', { name: 'Pausar el tráiler' }).click()
  await expect(page.locator('#trailer')).toHaveJSProperty('paused', true)
  expect(e).toEqual([])
})
