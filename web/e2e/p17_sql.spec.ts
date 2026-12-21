import { test, expect } from './support/step'
import { download, isPng, readText, tid } from './support/web'

const speciesSql = 'SELECT species, count(*) n FROM observations GROUP BY 1 ORDER BY 2 DESC'

test('P17 Requêtes SQL personnalisées @web', async ({ page, step, context }) => {
  await step('P17.01', 'Ouvrir /sql et choisir « Bilan par département »', async () => {
    await page.goto('/')
    await expect(tid(page, 'nav.sql')).toBeVisible({ timeout: 30_000 })
    await tid(page, 'nav.sql').click()
    await tid(page, 'sql.example.0').click()
    await expect(tid(page, 'sql.editor')).toHaveValue(/departement_code/)
  })

  await step('P17.02', 'Exécuter l\'exemple', async () => {
    await tid(page, 'sql.run').click()
    await expect(tid(page, 'sql.result.table')).toBeVisible({ timeout: 30_000 })
    const count = await tid(page, 'sql.result.rowcount').innerText()
    expect(parseInt(count, 10)).toBeGreaterThan(0)
  })

  await step('P17.03', 'Saisir et exécuter une requête par espèce', async () => {
    await tid(page, 'sql.editor').fill(speciesSql)
    await tid(page, 'sql.run').click()
    await expect(tid(page, 'sql.result.rowcount')).toHaveText(/^[1-6] ligne/)
  })

  await step('P17.04', 'Graphe en barres, x = species, y = n', async () => {
    await tid(page, 'sql.chart.type').selectOption('bar')
    await tid(page, 'sql.chart.x').selectOption('species')
    await tid(page, 'sql.chart.y').selectOption('n')
    const chart = tid(page, 'sql.chart')
    await expect(chart.locator('svg')).toBeVisible()
    expect(await chart.locator('svg rect').count()).toBeGreaterThan(0)
  })

  await step('P17.05', 'Exporter CSV et PNG', async () => {
    const csv = await download(page, () => tid(page, 'sql.export_csv').click())
    expect(csv.size).toBeGreaterThan(0)
    expect(readText(csv.path)).toContain('species')
    const png = await download(page, () => tid(page, 'sql.export_png').click())
    expect(png.size).toBeGreaterThan(0)
    expect(isPng(png.path)).toBe(true)
  })

  await step('P17.06', 'Requête invalide « SELEC x »', async () => {
    await tid(page, 'sql.editor').fill('SELEC x')
    await tid(page, 'sql.run').click()
    await expect(tid(page, 'sql.error')).toBeVisible()
    await expect(tid(page, 'sql.error')).not.toBeEmpty()
    await expect(tid(page, 'sql.run')).toBeEnabled()
  })

  await step('P17.07', 'Ouvrir le lien de partage dans un nouvel onglet', async () => {
    await tid(page, 'sql.editor').fill(speciesSql)
    const opened = context.waitForEvent('page')
    await tid(page, 'sql.share').click()
    const other = await opened
    await other.waitForLoadState()
    await expect(tid(other, 'sql.editor')).toHaveValue(speciesSql, { timeout: 30_000 })
    await other.close()
  })

  await step('P17.08', 'Grosse requête : troncature et annulation', async () => {
    await tid(page, 'sql.editor').fill('SELECT * FROM range(1000000)')
    await page.evaluate(() => {
      const w = window as unknown as { __cancelSeen: boolean }
      w.__cancelSeen = false
      new MutationObserver(() => {
        if (document.querySelector('[data-testid="sql.cancel"]')) w.__cancelSeen = true
      }).observe(document.body, { childList: true, subtree: true })
    })
    await tid(page, 'sql.run').click()
    await expect(tid(page, 'sql.result.truncated')).toContainText('100', { timeout: 60_000 })
    await expect(tid(page, 'sql.result.truncated')).toContainText('premières lignes affichées')
    expect(await page.evaluate(() => (window as unknown as { __cancelSeen: boolean }).__cancelSeen)).toBe(true)
  })
})
