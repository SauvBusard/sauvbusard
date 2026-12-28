import { test, expect } from './support/step'
import { expected } from './support/seed'
import { download, isPng, readText, tid } from './support/web'
import { TOTP_SECRET_EMMA, freshTotp, login } from './support/real'

type Interval = { code: string | null; finished: number; success_rate: number | null; low: number | null; high: number | null; small: boolean }
type Cmp = Record<string, Record<'nests' | 'rate' | 'fledged' | 'effort', { value: number | null; baseline: number | null }>>

const intervals = expected.intervals as Record<string, Interval[]>
const compare = expected.compare['departement.y2026'] as Cmp
const effort = expected.effort.departement as Record<string, { year: number; k: number; days: number; index: number | null; low: number | null; high: number | null }[]>

const fr = (v: number, digits: number) => v.toLocaleString('fr-FR', { minimumFractionDigits: 0, maximumFractionDigits: digits })

test('P42 Analyse avancée @web', async ({ page, step }) => {
  test.setTimeout(180_000)
  await step('P42.01', 'Reproduction 2026 : trop peu de données grisé', async () => {
    await login(page, 'gest_emma', { code: await freshTotp(TOTP_SECRET_EMMA), next: '/analyse/reproduction?annee=2026' })
    await expect(tid(page, 'analysis.chart.success_habitat')).toBeVisible({ timeout: 60_000 })
    await tid(page, 'analysis.chart.success_habitat.toggle.table').click()
    const small = intervals.y2026.filter((r) => r.finished > 0 && r.small && r.code)
    expect(small.length).toBeGreaterThan(0)
    await expect(tid(page, 'analysis.chart.success_habitat.table')).toContainText('Trop peu de données pour conclure')
  })

  await step('P42.02', 'Tableau 2024 : taux, bornes de Wilson et n attendus', async () => {
    await page.goto('/analyse/reproduction?annee=2024')
    await tid(page, 'analysis.chart.success_habitat.toggle.table').click()
    const big = intervals.y2024.find((r) => !r.small && r.code)!
    const table = tid(page, 'analysis.chart.success_habitat.table')
    await expect(table).toBeVisible()
    const lineOf = async () => (await table.locator('tbody tr').allInnerTexts()).map((r) => r.split('\t').map((c) => c.trim())).find((c) => c[2] === String(big.finished))
    await expect.poll(lineOf, { message: `ligne n=${big.finished}` }).toBeTruthy()
    const line = (await lineOf())!
    const num = (s: string) => Number(s.replace(',', '.').replace('%', '').trim())
    const scale = line[3].includes('%') ? 100 : 1
    expect(num(line[3])).toBeCloseTo(big.success_rate! * scale, scale === 100 ? 0 : 2)
    expect(num(line[4])).toBeCloseTo(big.low! * scale, scale === 100 ? 0 : 2)
    expect(num(line[5])).toBeCloseTo(big.high! * scale, scale === 100 ? 0 : 2)
  })

  await step('P42.03', 'Clic sur une barre : puce de filtre croisé et URL', async () => {
    const bars = page.locator('[data-testid^="analysis.chart.success_habitat.row."]')
    await page.goto('/analyse?annee=2025')
    expect(intervals.y2025.every((r) => r.small)).toBe(true)
    await expect(tid(page, 'analysis.chart.success_habitat').getByText('Trop peu de données pour conclure', { exact: true })).toBeVisible({ timeout: 60_000 })
    await expect(bars).toHaveCount(0)
    await page.goto('/analyse?annee=2024')
    const bar = bars.first()
    await expect(bar).toBeVisible({ timeout: 60_000 })
    const code = (await bar.getAttribute('data-testid'))!.split('.').pop()!
    await bar.click()
    await expect(tid(page, 'analysis.crossfilter.chip.culture')).toBeVisible()
    await expect(page).toHaveURL(new RegExp(`x=culture(%3A|:)${code}`))
  })

  await step('P42.04', 'Brosse sur la phénologie, semaines 20 à 26', async () => {
    await page.goto('/analyse?annee=2025')
    const plot = tid(page, 'analysis.chart.phenology.plot')
    await expect(plot).toBeVisible({ timeout: 60_000 })
    await expect(tid(page, 'analysis.chart.phenology.brush')).toBeVisible({ timeout: 60_000 })
    const box = (await plot.boundingBox())!
    await page.mouse.move(box.x + box.width * 0.3, box.y + box.height / 2)
    await page.mouse.down()
    await page.mouse.move(box.x + box.width * 0.6, box.y + box.height / 2, { steps: 8 })
    await page.mouse.up()
    await expect(tid(page, 'analysis.crossfilter.chip.semaine')).toBeVisible()
    await expect(tid(page, 'analysis.crossfilter.chip.semaine')).toContainText(/Semaines? \d+/)
  })

  await step('P42.04b', 'Semaines au clavier, puis effacement', async () => {
    await page.goto('/analyse?annee=2025')
    await expect(tid(page, 'analysis.chart.phenology')).toBeVisible({ timeout: 60_000 })
    await tid(page, 'analysis.chart.phenology.week_from').fill('20')
    await tid(page, 'analysis.chart.phenology.week_to').fill('30')
    await tid(page, 'analysis.chart.phenology.week_to').press('Enter')
    await expect(tid(page, 'analysis.crossfilter.chip.semaine')).toContainText('20-30')
    await tid(page, 'analysis.chart.phenology.week_clear').click()
    await expect(tid(page, 'analysis.crossfilter.chip.semaine')).toHaveCount(0)
  })

  await step('P42.04c', 'Paramètres x conservés au rechargement', async () => {
    await page.goto('/analyse?annee=2025&x=semaine:20-26')
    await expect(tid(page, 'analysis.crossfilter.chip.semaine')).toContainText('20-26')
    await page.reload()
    await expect(tid(page, 'analysis.crossfilter.chip.semaine')).toContainText('20-26')
    await expect(page).toHaveURL(/annee=2025/)
    await expect(page).toHaveURL(/x=semaine(%3A|:)20-26/)
    await page.goBack()
    await page.goForward()
    await expect(tid(page, 'analysis.crossfilter.chip.semaine')).toContainText('20-26')
  })

  await step('P42.04d', 'Causes de pertes : échelle 0 à 100 %', async () => {
    await page.goto('/analyse/reproduction?annee=2025')
    const losses = tid(page, 'analysis.chart.losses')
    await expect(losses).toBeVisible({ timeout: 60_000 })
    await expect(losses).toContainText('0 % (0)')
    await expect(losses).toContainText('100 %')
  })

  await step('P42.04e', 'Export PNG de la carte, départements puis mailles', async () => {
    await page.goto('/analyse')
    await expect(tid(page, 'analysis.map')).toBeVisible({ timeout: 60_000 })
    for (const mode of ['departements', 'mailles']) {
      await tid(page, `analysis.map.mode.${mode}`).locator('xpath=..').click()
      const exportPng = tid(page, 'analysis.map.card.export_png')
      await expect(exportPng).toBeEnabled()
      const file = await download(page, () => exportPng.click())
      expect(file.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.png$/)
      expect(file.size).toBeGreaterThan(1000)
      expect(isPng(file.path)).toBe(true)
    }
  })

  await step('P42.05', 'Comparaison : valeurs et moyennes par département', async () => {
    await page.goto('/analyse/comparaison')
    const table = tid(page, 'analysis.compare.table')
    await expect(table).toBeVisible({ timeout: 60_000 })
    for (const [dep, c] of Object.entries(compare)) {
      const row = table.locator('tbody tr', { hasText: new RegExp(`^\\s*${dep}\\b`) })
      await expect(row).toBeVisible()
      const text = (await row.innerText()).replace(/\s+/g, ' ')
      expect(text, `${dep} nids`).toContain(`${c.nests.value} `)
      if (c.nests.baseline !== null) expect(text, `${dep} moyenne des nids`).toContain(`moy. ${fr(c.nests.baseline, 1)}`)
      if (c.effort.baseline !== null) expect(text, `${dep} moyenne d’effort`).toContain(`moy. ${fr(c.effort.baseline, 1)}`)
      if (c.fledged.baseline !== null) expect(text, `${dep} moyenne des envols`).toContain(`moy. ${fr(c.fledged.baseline, 1)}`)
    }
    await expect(tid(page, 'analysis.compare.table.sector')).toBeVisible()
  })

  await step('P42.06', 'Effort : indice par année et département', async () => {
    const cdp = await page.context().newCDPSession(page)
    await cdp.send('Emulation.setCPUThrottlingRate', { rate: 8 })
    await page.goto('/analyse/effort')
    const chart = tid(page, 'analysis.chart.effort_index')
    await expect(chart).toBeVisible({ timeout: 60_000 })
    await tid(page, 'analysis.chart.effort_index.toggle.table').click()
    const table = tid(page, 'analysis.chart.effort_index.table')
    await expect(table.locator('tbody tr').first()).toBeVisible()
    await cdp.send('Emulation.setCPUThrottlingRate', { rate: 1 })
    const cells: string[][] = await table.locator('tbody tr').evaluateAll((trs) => trs.map((tr) => [...tr.querySelectorAll('td, th')].map((c) => (c.textContent ?? '').trim())))
    for (const [dep, rows] of Object.entries(effort)) {
      for (const r of rows.filter((x) => x.index !== null)) {
        const line = cells.find((c) => c[0].startsWith(`${dep} `) && c[1] === String(r.year))
        expect(line, `${dep} ${r.year}`).toBeTruthy()
        expect(line!.slice(2, 7), `${dep} ${r.year}`).toEqual([String(r.k), String(r.days), fr(r.index!, 2), fr(r.low!, 2), fr(r.high!, 2)])
      }
    }
  })

  await step('P42.07', 'Carte : mode Secteurs', async () => {
    await page.goto('/analyse')
    await expect(tid(page, 'analysis.map')).toBeVisible({ timeout: 60_000 })
    await tid(page, 'analysis.map.mode.sectors').locator('xpath=..').click()
    await expect(tid(page, 'analysis.map.mode.sectors')).toBeChecked()
  })

  await step('P42.08', 'Exports PNG et CSV du graphe d’effort', async () => {
    await page.goto('/analyse/effort')
    await expect(tid(page, 'analysis.chart.effort_index')).toBeVisible({ timeout: 60_000 })
    const exportPng = tid(page, 'analysis.chart.effort_index.export_png')
    await expect(exportPng).toBeEnabled()
    const png = await download(page, () => exportPng.click())
    expect(png.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.png$/)
    expect(png.size).toBeGreaterThan(0)
    expect(isPng(png.path)).toBe(true)
    const dims = await import('node:fs').then((fs) => {
      const b = fs.readFileSync(png.path)
      return { w: b.readUInt32BE(16), h: b.readUInt32BE(20) }
    })
    expect(dims.w).toBeGreaterThan(800)
    const exportCsv = tid(page, 'analysis.chart.effort_index.export_csv')
    await expect(exportCsv).toBeEnabled()
    const csv = await download(page, () => exportCsv.click())
    expect(csv.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.csv$/)
    expect(readText(csv.path).length).toBeGreaterThan(10)
  })

  await step('P42.09', 'Phénologie : superposer les saisons', async () => {
    await page.goto('/analyse/phenologie')
    await expect(tid(page, 'analysis.chart.phenology')).toBeVisible({ timeout: 60_000 })
    await tid(page, 'analysis.compare_years').click()
    await expect(page).toHaveURL(/comparer=1/)
  })

  await step('P42.10', 'Rechargement : même état', async () => {
    await page.reload()
    await expect(page).toHaveURL(/comparer=1/)
    await expect(tid(page, 'analysis.compare_years')).toBeChecked()
    await expect(tid(page, 'analysis.chart.phenology')).toBeVisible()
  })
})
