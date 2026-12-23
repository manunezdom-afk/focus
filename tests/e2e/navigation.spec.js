import { test, expect } from '@playwright/test'

// Ejercita la interfaz móvil tanto en Chromium como en WebKit.
test.use({ viewport: { width: 393, height: 852 }, isMobile: true, hasTouch: true })


async function setup(page) {
  await page.addInitScript(() => {
    localStorage.setItem('focus_onboarding_completed_v1', '1')
    localStorage.setItem('focus_welcome_last', new Date().toISOString().slice(0, 10))
    localStorage.setItem('focus_hint_welcome-intro-v1', '1')
    localStorage.setItem('focus_hint_empty-day-v1', '1')
    localStorage.setItem('focus_boot_splash_seen', '1')
    localStorage.setItem('focus_install_dismissed', 'true')
  })
}

test.describe('Navegación entre vistas', () => {
  test('los 4 tabs cambian la vista correctamente', async ({ page }) => {
    await setup(page)
    await page.goto('/app')
    await page.waitForLoadState('networkidle')

    // Hoy (default): se ve el header "Hoy"
    await expect(page.getByRole('heading', { name: /^hoy$/i }).first()).toBeVisible()

    // Scope a la nav inferior — "calendario" en el topbar también matchea
    // por el botón "Importar / Exportar calendario", strict mode lo rechaza.
    const nav = page.locator('nav[aria-label="Navegación principal"]')

    // Tap Agenda → header "Agenda"
    await nav.getByRole('button', { name: 'Agenda' }).click()
    await expect(page.getByRole('heading', { name: /^agenda$/i }).first()).toBeVisible({ timeout: 4000 })

    // Tap Pendientes → header "Pendientes"
    await nav.getByRole('button', { name: 'Pendientes' }).click()
    await expect(page.getByRole('heading', { name: /^pendientes$/i }).first()).toBeVisible({ timeout: 4000 })

    // Tap Ajustes → header "Ajustes"
    await nav.getByRole('button', { name: 'Ajustes' }).click()
    await expect(page.getByRole('heading', { name: /^ajustes$/i }).first()).toBeVisible({ timeout: 4000 })

    // Volver a Hoy → header "Hoy"
    await nav.getByRole('button', { name: 'Hoy' }).click()
    await expect(page.getByRole('heading', { name: /^hoy$/i }).first()).toBeVisible({ timeout: 4000 })
  })

  test('aria-current="page" se actualiza al cambiar de tab', async ({ page }) => {
    await setup(page)
    await page.goto('/app')
    await page.waitForLoadState('networkidle')

    // En Hoy, el botón "Hoy" tiene aria-current="page".
    const miDiaTab = page.locator('nav[aria-label="Navegación principal"] button[aria-label="Hoy"]')
    await expect(miDiaTab).toHaveAttribute('aria-current', 'page')

    // Cambiar a Pendientes → ese botón debe tener aria-current="page".
    await page.locator('nav[aria-label="Navegación principal"]').getByRole('button', { name: 'Pendientes' }).click()
    const tareasTab = page.locator('nav[aria-label="Navegación principal"] button[aria-label="Pendientes"]')
    await expect(tareasTab).toHaveAttribute('aria-current', 'page')
    // Y Hoy ya no.
    await expect(miDiaTab).not.toHaveAttribute('aria-current', 'page')
  })

  test('reload preserva la vista activa via querystring', async ({ page }) => {
    await setup(page)
    // Llegar a una vista vía query y recargar — la app respeta el ?view=
    await page.goto('/app?view=tasks')
    await page.waitForLoadState('networkidle')
    await expect(page.getByRole('heading', { name: /^pendientes$/i }).first()).toBeVisible()

    await page.reload()
    await page.waitForLoadState('networkidle')
    await expect(page.getByRole('heading', { name: /^pendientes$/i }).first()).toBeVisible({ timeout: 4000 })
  })
})
