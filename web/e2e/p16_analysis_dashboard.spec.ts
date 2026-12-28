import { test, expect } from './support/step'
import { expected } from './support/seed'
import { download, isPng, readText, tid } from './support/web'
import { TOTP_SECRET_EMMA, freshTotp, login } from './support/real'

const tileKeys = ['pairs_observed', 'nests_located', 'nests_with_intervention', 'nests_failed', 'nests_success', 'fledged_total'] as const

async function expectTotals(page: import('@playwright/test').Page, totals: Record<string, number>) {
  for (const k of tileKeys) await expect(tid(page, `analysis.tile.${k}`).locator('.value'), k).toHaveText(String(totals[k] ?? 0), { timeout: 30_000 })
}

test('P16 Données : tableau de bord @web', async ({ page, step }) => {
  await step('P16.01', 'Ouvrir /analyse', async () => {
    await login(page, 'gest_emma', { code: await freshTotp(TOTP_SECRET_EMMA), next: '/analyse' })
    await expect(tid(page, 'analysis.screen')).toBeVisible({ timeout: 60_000 })
    await expect(tid(page, 'sidebar.group.analysis')).toBeVisible()
    await expect(tid(page, 'analysis.tile.pairs_observed')).toBeVisible()
    await expect(tid(page, 'analysis.map')).toBeVisible()
    await expect(tid(page, 'analysis.chart.phenology')).toBeVisible()
    await expect(tid(page, 'analysis.snapshot_date')).toContainText(/données du/i)
  })

  await step('P16.02', 'Saison 2025', async () => {
    await tid(page, 'filters.year').selectOption('2025')
    await expect(page).toHaveURL(/annee=2025/)
    await expectTotals(page, expected.summary.y2025.totals)
  })

  await step('P16.03', 'Département 88 (pas de filtre de région : une seule région)', async () => {
    await expect(tid(page, 'filters.region')).toHaveCount(0)
    await expectTotals(page, expected.summary.y2025.totals)
    await tid(page, 'filters.departement').selectOption('88')
    await expectTotals(page, expected.summary['y2025.d88'].totals)
    await expect(page).toHaveURL(/dep=88/)
    await expect(tid(page, 'analysis.map')).toBeVisible()
  })

  await step('P16.04', 'Exporter PNG de la phénologie', async () => {
    const file = await download(page, () => tid(page, 'analysis.chart.phenology.export_png').click())
    expect(file.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.png$/)
    expect(file.size).toBeGreaterThan(0)
    expect(isPng(file.path)).toBe(true)
  })

  await step('P16.05', 'Reproduction : tableau du succès par culture, export CSV', async () => {
    await tid(page, 'sidebar.item.reproduction').click()
    await expect(tid(page, 'analysis.chart.success_habitat')).toBeVisible({ timeout: 30_000 })
    await tid(page, 'analysis.chart.success_habitat.toggle.table').click()
    const table = tid(page, 'analysis.chart.success_habitat.table')
    await expect(table).toBeVisible()
    await expect(table.locator('tbody tr').first()).toBeVisible()
    const file = await download(page, () => tid(page, 'analysis.chart.success_habitat.export_csv').click())
    expect(file.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.csv$/)
    const lines = readText(file.path).replace(/^\uFEFF/, '').split(/\r?\n/).filter((l) => l.length > 0)
    expect(lines.length).toBeGreaterThan(1)
    await expect(table.locator('tbody tr')).toHaveCount(lines.length - 1)
  })

  await step('P16.05b', 'Qualité : les graphes par saison sont annoncés « Toutes saisons »', async () => {
    await tid(page, 'sidebar.item.quality').click()
    await expect(tid(page, 'analysis.chart.photo_share.badge')).toHaveText('Toutes saisons')
    await expect(tid(page, 'analysis.chart.unknown_share.badge')).toHaveText('Toutes saisons')
    await expect(tid(page, 'analysis.chart.score.badge')).toHaveCount(0)
  })

  await step('P16.06', 'Marques : chercher R12', async () => {
    await tid(page, 'sidebar.item.tags').click()
    await tid(page, 'analysis.tags.search').fill('R12')
    await tid(page, 'analysis.tags.search').press('Enter')
    const result = tid(page, 'analysis.tags.result')
    await expect(result).toBeVisible()
    const dates = await result.locator('tbody tr td:first-child').allTextContents()
    expect(dates.length).toBeGreaterThan(0)
    const asIso = dates.map((d) => d.trim().split('/').reverse().join('-'))
    expect(asIso).toEqual([...asIso].sort())
  })

  await step('P16.07', 'Jeux de données : téléchargements authentifiés et dictionnaire', async () => {
    await tid(page, 'sidebar.item.data').click()
    await expect(tid(page, 'data.screen')).toBeVisible()
    await expect(tid(page, 'data.snapshot_date')).toBeVisible()
    await expect(tid(page, 'data.notice')).toContainText('ne diffusez pas les localisations de nids')
    const links = page.locator('[data-testid^="data.download."]')
    await expect(links.first()).toBeVisible()
    const names = await links.evaluateAll((els) => els.map((e) => (e as HTMLElement).dataset.testid!.replace('data.download.', '')))
    expect(names.length).toBeGreaterThan(1)
    for (const name of names) {
      const file = await download(page, () => tid(page, `data.download.${name}`).click())
      expect(file.name).toBe(name)
      expect(file.size, name).toBeGreaterThan(0)
    }
    await tid(page, 'data.dictionary_link').click()
    await expect(page).toHaveURL(/\/donnees\/dictionnaire/)
    await expect(tid(page, 'data.dictionary')).toBeVisible()
    await expect(tid(page, 'data.dictionary')).toContainText('observed_on')
    await tid(page, 'data.dictionary.search').fill('date')
    await expect(tid(page, 'data.dictionary')).not.toContainText('breeding_index')
  })
})
