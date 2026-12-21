import { test, expect } from './support/step'
import { download, expectTile, isPng, readText, tid } from './support/web'
import { expected } from './support/seed'

const tileKeys = ['pairs_observed', 'nests_located', 'nests_with_intervention', 'nests_failed', 'nests_success', 'fledged_total', 'observations'] as const

async function expectTotals(page: import('@playwright/test').Page, totals: Record<string, number>) {
  for (const key of tileKeys) await expectTile(page, key, totals[key])
}

test('P16 Site d\'analyse : tableau de bord @web', async ({ page, step }) => {
  await step('P16.01', 'Ouvrir /', async () => {
    await page.goto('/')
    await expect(tid(page, 'dash.tile.pairs_observed')).toBeVisible({ timeout: 30_000 })
    await expect(tid(page, 'dash.map')).toBeVisible()
    await expect(tid(page, 'dash.chart.phenology')).toBeVisible()
    await expect(tid(page, 'dash.snapshot_date')).toContainText('Données du')
  })

  await step('P16.02', 'Filtrer sur l\'année 2025', async () => {
    await tid(page, 'dash.filter.year').selectOption('2025')
    await expectTotals(page, expected.summary.y2025.totals)
  })

  await step('P16.03', 'Région Grand Est puis département 88', async () => {
    await tid(page, 'dash.filter.region').selectOption('44')
    await expectTotals(page, expected.summary['y2025.r44'].totals)
    await tid(page, 'dash.filter.departement').selectOption('88')
    await expectTotals(page, expected.summary['y2025.d88'].totals)
    await expect(tid(page, 'dash.map')).toBeVisible()
  })

  await step('P16.04', 'Exporter PNG de la phénologie', async () => {
    const file = await download(page, () => tid(page, 'dash.chart.phenology.export_png').click())
    expect(file.size).toBeGreaterThan(0)
    expect(isPng(file.path)).toBe(true)
  })

  await step('P16.05', 'Page Nids : exporter CSV du tableau par culture', async () => {
    await tid(page, 'nav.nids').click()
    const table = tid(page, 'nids.table.habitats')
    await expect(table).toBeVisible()
    await expect(table.locator('tbody tr').first()).toBeVisible()
    const rows = await table.locator('tbody tr').count()
    const file = await download(page, () => tid(page, 'nids.table.habitats.export_csv').click())
    expect(file.size).toBeGreaterThan(0)
    const lines = readText(file.path).split('\n').filter((l) => l.length > 0)
    expect(lines.length - 1).toBe(rows)
  })

  await step('P16.06', 'Page Marques : chercher R12', async () => {
    await tid(page, 'nav.marques').click()
    await tid(page, 'tags.search').fill('R12')
    await tid(page, 'tags.search').press('Enter')
    const result = tid(page, 'tags.result')
    await expect(result).toBeVisible()
    const dates = await result.locator('tbody tr td:first-child').allTextContents()
    expect(dates.length).toBeGreaterThan(0)
    expect(dates).toEqual([...dates].sort())
  })

  await step('P16.07', 'Page Données : chaque lien répond 200', async () => {
    await tid(page, 'nav.donnees').click()
    const links = page.locator('[data-testid^="data.download."]')
    await expect(links.first()).toBeVisible()
    const hrefs = await links.evaluateAll((els) => els.map((e) => (e as HTMLAnchorElement).href))
    expect(hrefs.length).toBeGreaterThan(1)
    for (const href of hrefs) {
      const res = await page.request.get(href)
      expect(res.status(), href).toBe(200)
    }
  })
})
