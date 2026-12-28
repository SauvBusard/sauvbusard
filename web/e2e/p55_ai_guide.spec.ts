import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { test, expect, T, signIn } from './support/mock'
import { SNAPSHOT_DIR } from './support/mock/snapshot.js'
import { dataset } from './support/seed'

const nestGroups = new Set(
  (dataset.nests as { season_year: number; species: string; deleted_at?: string | null }[]).filter((n) => !n.deleted_at).map((n) => `${n.season_year}|${n.species}`)
).size

const readClipboard = (page: import('@playwright/test').Page) => page.evaluate(() => navigator.clipboard.readText())

test('P55 Aide IA pour le SQL @web-mock', async ({ page, context, mock, step }) => {
  await context.grantPermissions(['clipboard-read', 'clipboard-write'])
  let guide = ''
  mock.state.users.find((u: { key: string }) => u.key === 'alice').role = 'data_manager'
  let generatedAt = ''

  await step('P55.01', 'Page réservée aux membres, accessible depuis l’analyse', async () => {
    await page.goto('/analyse/aide-ia')
    await expect(page).toHaveURL(/\/connexion\?suite=%2Fanalyse%2Faide-ia/)
    await expect(T(page, 'ai.screen')).toHaveCount(0)
    expect(mock.snapshotCalls).toEqual([])
    await signIn(page, 'obs_alice', { next: '/analyse' })
    await expect(T(page, 'sidebar.item.ai_help')).toBeVisible({ timeout: 30_000 })
    await T(page, 'sidebar.item.ai_help').click()
    await expect(page).toHaveURL(/\/analyse\/aide-ia/)
    await expect(T(page, 'ai.screen')).toBeVisible()
    await expect(T(page, 'ai.snapshot_date')).toContainText(/données du \d{2}\/\d{2}\/\d{4}/i)
    await expect(T(page, 'ai.privacy_notice')).toContainText('localisation de nid')
    await expect(T(page, 'topbar.breadcrumbs')).toContainText('Aide IA')
    await expect(T(page, 'ai.screen')).toContainText('Réservé aux membres')
    await expect(T(page, 'ai.screen')).not.toContainText(/ODbL|données ouvertes|licence/i)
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
    const manifest = JSON.parse(readFileSync(join(SNAPSHOT_DIR, 'manifest.json'), 'utf8')) as { generated_at: string }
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
    const other = await page.request.get('/robots.txt')
    expect(other.status()).toBe(200)
    expect(other.headers()['access-control-allow-origin']).toBeUndefined()
    expect((await page.request.get('/sample-snapshot/manifest.json')).headers()['content-type']).not.toContain('json')
  })

  await step('P55.10', 'Serveur MCP : quatre configurations, jeton personnel, publication annoncée honnêtement', async () => {
    await page.goto('/analyse/aide-ia')
    const section = T(page, 'ai.mcp')
    await expect(section).toBeVisible()
    await expect(T(page, 'ai.mcp.tabs').getByRole('tab')).toHaveText(['Claude Code', 'Claude Desktop', 'OpenAI Codex CLI', 'Mistral Vibe'])
    await expect(T(page, 'ai.mcp.setup.0')).toHaveAttribute('data-client', 'claude-code')
    await T(page, 'ai.mcp.tabs.codex').click()
    await expect(T(page, 'ai.mcp.setup.0')).toHaveCount(0)
    await expect(T(page, 'ai.mcp.setup.2')).toContainText('~/.codex/config.toml')
    await expect(T(page, 'ai.mcp.pending')).toHaveCount(0)
    await expect(T(page, 'ai.mcp.setup.2')).toContainText('releases/download/mcp-v0.2.0/sauvbusard-mcp-0.2.0.tgz')
    await expect(section).toContainText('Compte > Sécurité > Jetons d’accès')
    await T(page, 'ai.mcp.setup.2.copy').click()
    const codex = await readClipboard(page)
    expect(codex).toContain('[mcp_servers.sauvbusard]')
    expect(codex).toContain('env_vars = ["SAUVBUSARD_TOKEN"]')
    expect(codex).not.toMatch(/sbp_[A-Za-z0-9_-]{43}/)
    await T(page, 'ai.mcp.token').click()
    await expect(page).toHaveURL(/\/compte\/securite/)
    await expect(T(page, 'account.tokens')).toBeVisible()
  })

  await step('P55.11', 'Analyse : tant que le bilan n’est pas prêt, des squelettes et aucun chiffre factice', async () => {
    await page.addInitScript(() => {
      const seen = { busy: false, skeleton: false, leak: false }
      ;(window as unknown as { __tiles: typeof seen }).__tiles = seen
      new MutationObserver(() => {
        const tiles = document.querySelector('[data-testid="analysis.tiles"]')
        if (!tiles || tiles.getAttribute('aria-busy') !== 'true') return
        seen.busy = true
        if (tiles.querySelector('[data-testid="analysis.tile.pairs_observed"] [role="status"]')) seen.skeleton = true
        if (tiles.querySelector('.value')) seen.leak = true
      }).observe(document, { subtree: true, childList: true, attributes: true })
    })
    await page.goto('/analyse')
    await expect(T(page, 'analysis.tiles')).toHaveAttribute('aria-busy', 'false', { timeout: 60_000 })
    await expect(T(page, 'analysis.tile.pairs_observed').locator('.value')).toBeVisible()
    const seen = await page.evaluate(() => (window as unknown as { __tiles: { busy: boolean; skeleton: boolean; leak: boolean } }).__tiles)
    expect(seen).toEqual({ busy: true, skeleton: true, leak: false })
  })

  await step('P55.12', 'Compte en attente : pas d’aide IA, écran d’attente', async () => {
    await T(page, 'topbar.account').click()
    await T(page, 'account.logout').click()
    await expect(T(page, 'auth.login.screen')).toBeVisible()
    await signIn(page, 'obs_attente')
    await page.goto('/analyse/aide-ia')
    await expect(T(page, 'gate.pending')).toBeVisible()
    await expect(T(page, 'ai.screen')).toHaveCount(0)
    await expect(T(page, 'sidebar.item.ai_help')).toHaveCount(0)
  })
})
