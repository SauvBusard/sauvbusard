import { test, expect } from './support/step'
import { expected } from './support/seed'
import { tid } from './support/web'
import { login } from './support/real'

const tileKeys = ['pairs_observed', 'nests_located', 'nests_with_intervention', 'nests_failed', 'nests_success', 'fledged_total', 'fledged_thanks_to_protection'] as const

const cases: [string, string, string][] = [
  ['P16.A1', 'y2024', 'annee=2024'],
  ['P16.A2', 'y2025', 'annee=2025'],
  ['P16.A3', 'y2026', 'annee=2026'],
  ['P16.A4', 'y2026.d54', 'annee=2026&dep=54'],
  ['P16.A5', 'y2025.d88', 'annee=2025&dep=88'],
  ['P16.A6', 'y2026.r44', 'annee=2026&reg=44'],
  ['P16.A7', 'y2026.d54.cyaneus', 'annee=2026&dep=54&esp=cyaneus']
]

test('P16 Tableau de bord : tuiles du snapshot d\'exemple contre expected.json @web', async ({ page, step }) => {
  for (const [id, key, query] of cases) {
    await step(id, `Tuiles ${key}`, async () => {
      if (id === 'P16.A1') await login(page, 'obs_alice', { next: `/analyse?${query}` })
      else await page.goto(`/analyse?${query}`)
      await expect(tid(page, 'analysis.tile.pairs_observed')).toBeVisible({ timeout: 60_000 })
      const totals = expected.summary[key].totals as Record<string, number>
      for (const k of tileKeys) {
        await expect(tid(page, `analysis.tile.${k}`).locator('.value'), `${key} ${k}`).toHaveText(String(totals[k] ?? 0), { timeout: 30_000 })
      }
    })
  }

  await step('P16.A8', 'Filtre croisé par l\'URL : puces et saisie clavier des semaines', async () => {
    await page.goto('/analyse?annee=2025&x=semaine:20-26')
    await expect(tid(page, 'analysis.crossfilter.chip.semaine')).toContainText('Semaines 20-26')
    await expect(tid(page, 'analysis.chart.phenology.week_from')).toHaveValue('20')
    await tid(page, 'analysis.chart.phenology.week_to').fill('30')
    await tid(page, 'analysis.chart.phenology.week_to').press('Enter')
    await expect(tid(page, 'analysis.crossfilter.chip.semaine')).toContainText('Semaines 20-30')
    await tid(page, 'analysis.chart.phenology.week_clear').click()
    await expect(tid(page, 'analysis.crossfilter.chip.semaine')).toHaveCount(0)
  })
})
