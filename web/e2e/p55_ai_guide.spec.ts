import { test, expect, T } from './support/mock'
import { dataset } from './support/seed'

const nestGroups = new Set(
  (dataset.nests as { season_year: number; species: string; deleted_at?: string | null }[]).filter((n) => !n.deleted_at).map((n) => `${n.season_year}|${n.species}`)
).size

const readClipboard = (page: import('@playwright/test').Page) => page.evaluate(() => navigator.clipboard.readText())

test('P55 Aide IA pour le SQL @web-mock', async ({ page, context, mock: _mock, step }) => {
  await context.grantPermissions(['clipboard-read', 'clipboard-write'])
  let guide = ''
  let generatedAt = ''

  await step('P55.01', 'Page accessible depuis l’analyse', async () => {
    await page.goto('/analyse')
    await expect(T(page, 'sidebar.item.ai_help')).toBeVisible({ timeout: 30_000 })
    await T(page, 'sidebar.item.ai_help').click()
    await expect(page).toHaveURL(/\/analyse\/aide-ia/)
    await expect(T(page, 'ai.screen')).toBeVisible()
    await expect(T(page, 'ai.snapshot_date')).toContainText(/données du \d{2}\/\d{2}\/\d{4}/i)
    await expect(T(page, 'ai.privacy_notice')).toContainText('localisation de nid')
    await expect(T(page, 'topbar.breadcrumbs')).toContainText('Aide IA')
    await expect(T(page, 'ai.mcp')).toHaveCount(0)
  })

  await step('P55.02', 'Copier le guide', async () => {
    await expect(T(page, 'ai.copy_guide')).toBeEnabled({ timeout: 30_000 })
    await T(page, 'ai.copy_guide').click()
    await expect(T(page, 'toast')).toContainText('Guide copié')
    guide = await readClipboard(page)
    expect(guide).toMatch(/^# Guide SQL SauvBusard pour assistants IA/)
    expect(guide).toContain('CREATE OR REPLACE TABLE nests')
    expect(guide).toContain('### E20.')
    const res = await page.request.get('/llms-full.txt')
    expect(guide).toBe(await res.text())
  })

  await step('P55.03', 'Copier le contexte et ma question', async () => {
    const manifest = (await (await page.request.get('/sample-snapshot/manifest.json')).json()) as { generated_at: string }
    generatedAt = manifest.generated_at
    await T(page, 'ai.question').fill('Quel est le taux de succès par culture en 2025 ?')
    await T(page, 'ai.copy_context').click()
    const text = await readClipboard(page)
    expect(text).toContain(guide.trim())
    expect(text).toContain(generatedAt)
    expect(text).toContain('Ma question : Quel est le taux de succès par culture en 2025 ?')
    expect(text).not.toMatch(/-?\d{1,2}\.\d{4,}\s*,\s*-?\d{1,3}\.\d{4,}/)
  })

  await step('P55.04', 'Tables et colonnes affichées', async () => {
    for (const name of ['observations', 'nests', 'nest_visits', 'chicks', 'departements', 'species', 'codes']) {
      await expect(T(page, `ai.table.${name}`)).toBeVisible()
    }
    await expect(T(page, 'ai.table.nests')).toContainText('fledged_total')
    await expect(T(page, 'ai.table.nests')).toContainText('DATE')
    const schema = (await (await page.request.get('/ai/schema.json')).json()) as { examples: unknown[] }
    expect(schema.examples.length).toBeGreaterThanOrEqual(20)
    await expect(T(page, 'ai.examples').locator('article')).toHaveCount(schema.examples.length)
  })

  await step('P55.05', 'Exemple copié', async () => {
    await T(page, 'ai.example.E02.copy').click()
    expect(await readClipboard(page)).toContain('FROM nests n')
  })

  await step('P55.06', 'Ouvrir l’exemple dans l’éditeur et l’exécuter', async () => {
    await T(page, 'ai.example.E02.open').click()
    await expect(page).toHaveURL(/\/sql#q=/)
    await expect(T(page, 'sql.editor').locator('.cm-content')).toContainText('JOIN species s', { timeout: 30_000 })
    await T(page, 'sql.editor').locator('.cm-content').click()
    await page.keyboard.press('Control+Enter')
    await expect(T(page, 'sql.result.rowcount')).toHaveText(`${nestGroups} lignes`, { timeout: 60_000 })
  })

  await step('P55.07', 'Requête en erreur : copier pour mon assistant', async () => {
    await expect(T(page, 'sql.ai_copy_error')).toHaveCount(0)
    const content = T(page, 'sql.editor').locator('.cm-content')
    await content.click()
    await page.keyboard.press('Control+a')
    await page.keyboard.press('Delete')
    await page.keyboard.insertText('SELECT nope FROM nests')
    await page.keyboard.press('Control+Enter')
    await expect(T(page, 'sql.error')).toBeVisible({ timeout: 30_000 })
    await T(page, 'sql.ai_copy_error').click()
    await expect(T(page, 'toast').filter({ hasText: 'requête et erreur copiés' })).toBeVisible()
    const text = await readClipboard(page)
    expect(text).toContain(guide.trim())
    expect(text).toContain('SELECT nope FROM nests')
    expect(text).toMatch(/nope/i)
    expect(text).toContain("Message d'erreur DuckDB")
  })

  await step('P55.08', 'Entrées de l’éditeur : bouton et raccourci g i', async () => {
    await T(page, 'sql.ai_help').click()
    await expect(T(page, 'ai.screen')).toBeVisible()
    await page.goto('/sql')
    await expect(T(page, 'sql.screen')).toBeVisible()
    await page.locator('body').click({ position: { x: 700, y: 5 } })
    await page.keyboard.press('g')
    await page.keyboard.press('i')
    await expect(page).toHaveURL(/\/analyse\/aide-ia/)
    await page.keyboard.press('?')
    await expect(T(page, 'shortcuts.dialog')).toContainText('aide IA')
    await page.keyboard.press('Escape')
  })

  await step('P55.09', 'Fichiers statiques du site construit', async () => {
    const expectations: [string, string][] = [
      ['/llms.txt', 'text/plain; charset=utf-8'],
      ['/llms-full.txt', 'text/plain; charset=utf-8'],
      ['/ai/schema.json', 'application/json']
    ]
    for (const [path, type] of expectations) {
      const res = await page.request.get(path)
      expect(res.status(), path).toBe(200)
      expect(res.headers()['content-type'], path).toBe(type)
      expect(res.headers()['access-control-allow-origin'], path).toBe('*')
    }
    await expect(T(page, 'ai.link.llms.txt')).toBeVisible()
    const index = await (await page.request.get('/llms.txt')).text()
    expect(index).toMatch(/^# .+/)
    expect(index).toContain('https://bird.bb-bbb.com/llms-full.txt')
    const other = await page.request.get('/sample-snapshot/manifest.json')
    expect(other.headers()['access-control-allow-origin']).toBeUndefined()
  })
})
