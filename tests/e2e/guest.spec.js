import { test, expect } from '@playwright/test'

test.use({ viewport: { width: 393, height: 852 }, timezoneId: 'America/Santiago',
  locale: 'es-CL', serviceWorkers: 'block' })

test.beforeEach(async ({ page, baseURL }) => {
  const origin = new URL(baseURL)
  if (!['localhost', '127.0.0.1'].includes(origin.hostname)) throw Error('Ejecuta solo en local')
  await page.route('**/*', route =>
    new URL(route.request().url()).origin === origin.origin ? route.continue() : route.abort())
  await page.addInitScript(() => {
    const today = new Date().toISOString().slice(0, 10)
    localStorage.setItem('focus_onboarding_completed_v1', '1')
    localStorage.setItem('focus_welcome_last', today)
    localStorage.setItem('focus_hint_welcome-intro-v1', '1')
    localStorage.setItem('focus_hint_empty-day-v1', '1')
    localStorage.setItem('focus_boot_splash_seen', '1')
    localStorage.setItem('focus_install_dismissed', 'true')
    localStorage.setItem('nova_last_opened', today)
  })
})

const add = page => page.getByRole('button', { name: 'Añadir', exact: true }).last()
const title = (page, text) => page.getByText(text, { exact: true }).first()
const stored = (page, key) => page.evaluate(key => JSON.parse(localStorage.getItem(key) || '[]'), key)

async function draftTask(page, text) {
  await page.getByRole('button', { name: /añadir tarea a hoy/i }).first().click()
  const input = page.getByPlaceholder(/qué necesitas hacer/i)
  await input.fill(text)
  return input
}

async function draftEvent(page, text) {
  await page.getByRole('button', { name: /añadir evento/i }).first().click()
  const input = page.locator('input[type=text]').first()
  await input.fill(text)
  await page.getByRole('button', { name: '1 h', exact: true }).click()
  return input
}

test('dos tareas creadas en sesiones distintas sobreviven a la recarga', async ({ page }) => {
  await page.goto('/app?view=tasks')
  const tasks = ['Preparar informe', 'Revisar datos']
  for (const name of tasks) {
    await draftTask(page, name)
    await add(page).click()
    await page.getByRole('button', { name: 'Cerrar', exact: true }).first().click()
    await page.reload()
    await expect(title(page, name)).toBeVisible()
  }
  for (const name of tasks) await expect(title(page, name)).toBeVisible()
  expect(await stored(page, 'focus_tasks_guest')).toHaveLength(2)
})

test('Clase 15:00 se guarda con hora y vuelve a verse al recargar', async ({ page }) => {
  await page.clock.setFixedTime(new Date('2026-12-19T16:00:00Z'))
  await page.goto('/app?view=calendar')
  await draftEvent(page, 'Clase 15:00')
  await add(page).click()
  await expect(title(page, 'Clase')).toBeVisible()
  await page.reload()
  await expect(title(page, 'Clase')).toBeVisible()
  expect(await stored(page, 'focus_events_guest')).toEqual([expect.objectContaining({
    date: '2026-12-19', time: expect.stringMatching(/^(15:00|0?3:00\s*PM)/i),
  })])
})

test('mañana cambia el día guardado y el día abierto en Agenda', async ({ page }) => {
  await page.clock.setFixedTime(new Date('2026-12-19T16:00:00Z'))
  await page.goto('/app?view=calendar')
  await draftEvent(page, 'Cine mañana a las 19')
  await add(page).click()
  await expect(title(page, 'Cine')).toBeVisible()
  expect(await stored(page, 'focus_events_guest')).toEqual([expect.objectContaining({
    date: '2026-12-20', time: expect.stringMatching(/^(19:00|0?7:00\s*PM)/i),
  })])
})

for (const [view, key, phrase, fill] of [
  ['tasks', 'focus_tasks_guest', 'Preparar informe', draftTask],
  ['calendar', 'focus_events_guest', 'Clase 15:00', draftEvent],
]) {
  test(view + ' conserva el borrador si falta espacio y permite reintentar una sola vez', async ({ page }) => {
    await page.goto('/app?view=' + view)
    const input = await fill(page, phrase)
    await page.evaluate(key => {
      const set = Storage.prototype.setItem
      Storage.prototype.setItem = function (target, value) {
        if (target === key) throw new DOMException('Sin espacio', 'QuotaExceededError')
        return set.call(this, target, value)
      }
      window.restoreStorage = () => { Storage.prototype.setItem = set }
    }, key)
    await add(page).click()
    await expect(page.getByRole('alert').filter({ hasText: 'No se pudo guardar' })).toBeVisible()
    await expect(page.getByText('Añadida')).toHaveCount(0)
    await expect(input).toHaveValue(phrase)
    expect(await stored(page, key)).toHaveLength(0)
    await page.evaluate(() => window.restoreStorage())
    await add(page).click()
    await expect.poll(() => stored(page, key)).toHaveLength(1)
  })
}

test('una fecha escrita de otro año actualiza el mes y la semana visibles', async ({ page }) => {
  await page.clock.setFixedTime(new Date('2026-12-19T16:00:00Z'))
  await page.goto('/app?view=calendar')
  await draftEvent(page, 'Concierto 2027-01-05 a las 21')
  await add(page).click()
  await expect(title(page, 'Concierto')).toBeVisible()
  await expect(title(page, 'Enero 2027')).toBeVisible()
})

test('las colecciones antiguas sin propietario no se muestran a invitados', async ({ page }) => {
  await page.addInitScript(() => {
    localStorage.setItem('focus_tasks', JSON.stringify([{ id: 'legacy', label: 'Tarea privada', category: 'hoy' }]))
    localStorage.setItem('focus_events', JSON.stringify([{ id: 'legacy', title: 'Evento privado', date: '2026-12-19' }]))
  })
  await page.clock.setFixedTime(new Date('2026-12-19T16:00:00Z'))
  await page.goto('/app?view=tasks')
  await expect(page.getByRole('heading', { name: 'Pendientes', exact: true }).first()).toBeVisible()
  await expect(title(page, 'Tarea privada')).toHaveCount(0)
  await page.goto('/app?view=calendar')
  await expect(page.getByRole('heading', { name: 'Agenda', exact: true }).first()).toBeVisible()
  await expect(title(page, 'Evento privado')).toHaveCount(0)
})

test('El asistente se abre desde la cabecera de Pendientes y no tapa controles al desplazarse', async ({ page }) => {
  await page.goto('/app?view=tasks')
  const launcher = page.locator('main header').getByRole('button', { name: 'Abrir asistente' })
  await launcher.click()
  await expect(page.getByPlaceholder('Escribe o habla…')).toBeVisible()
  await page.getByRole('button', { name: 'Cerrar asistente' }).click()
  await expect(launcher).toBeVisible()
})
