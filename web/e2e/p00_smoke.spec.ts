import { test, expect } from './support/step'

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
