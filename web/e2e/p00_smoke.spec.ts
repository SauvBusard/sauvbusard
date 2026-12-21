import { test, expect } from './support/step'
import { byKey, typeInto } from './support/flutter'
import { password } from './support/seed'

test('P00 fumée app web @web-app', async ({ page, step }) => {
  await step('P00.01', 'Lancer l\'app web', async () => {
    await page.goto('/')
    await expect(byKey(page, 'auth.login.screen')).toBeVisible({ timeout: 30_000 })
  })
  await step('P00.02', 'Se connecter avec obs_alice', async () => {
    await typeInto(page, 'auth.login.email', 'alice@example.test')
    await typeInto(page, 'auth.login.password', password)
    await byKey(page, 'auth.login.submit').click()
  })
  await step('P00.03', 'La carte et la barre de navigation sont visibles', async () => {
    await expect(byKey(page, 'shell.nav.map')).toBeVisible({ timeout: 20_000 })
    await expect(byKey(page, 'map.view')).toBeVisible()
  })
})

test('P00 fumée site d\'analyse @web', async ({ page, step }) => {
  await step('P00.01', 'Ouvrir le tableau de bord', async () => {
    await page.goto('/')
    await expect(page.getByTestId('dash.tile.pairs_observed')).toBeVisible({ timeout: 30_000 })
  })
  await step('P00.02', 'La carte et la date du snapshot sont visibles', async () => {
    await expect(page.getByTestId('dash.map')).toBeVisible()
    await expect(page.getByTestId('dash.snapshot_date')).toBeVisible()
  })
})
