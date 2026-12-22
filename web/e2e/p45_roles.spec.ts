import type { Page } from '@playwright/test'
import { test, expect, T, TOTP, fixtures, signIn } from './support/mock'
import { download, readText } from './support/web'
import { leaks, parseCsv, type Hidden } from './support/csv'

const ids = fixtures.ids

type Rec = { id: string; lat: number; lon: number; author_id: string; sector_id: string | null; sensitive?: boolean; deleted_at: string | null; lieu_dit?: string | null }

async function logout(page: Page) {
  await T(page, 'topbar.account').click()
  await T(page, 'account.logout').click()
  await expect(T(page, 'auth.login.screen')).toBeVisible()
}

test('P45 Rôles, floutage et accès au bureau @web-mock', async ({ page, mock, step }) => {
  const chloe = mock.state.users.find((u: { key: string }) => u.key === 'chloe')
  const scripts: string[] = []
  page.on('request', (r) => {
    if (r.resourceType() === 'script') scripts.push(r.url())
  })
  const blurredFor = (kind: 'nests' | 'observations'): Hidden[] =>
    (mock.state[kind] as Rec[]).filter((r) => !r.deleted_at && (kind === 'nests' || r.sensitive) && r.author_id !== chloe.id && !(kind === 'nests' && chloe.coordinator_sector_ids.includes(r.sector_id)) && !(kind === 'observations' && chloe.coordinator_sector_ids.includes(r.sector_id))).map((r) => ({ id: r.id, lat: r.lat, lon: r.lon }))

  await step('P45.01', 'Anonyme : pages publiques, aucune page de données', async () => {
    for (const path of ['/analyse', '/analyse/phenologie', '/sql', '/donnees', '/donnees/dictionnaire']) {
      await page.goto(path)
      await expect(page).toHaveURL(/\/connexion\?suite=/)
      await expect(T(page, 'auth.login.screen')).toBeVisible()
      await expect(T(page, 'analysis.screen')).toHaveCount(0)
      await expect(T(page, 'data.screen')).toHaveCount(0)
    }
    for (const path of ['/regles', '/a-propos', '/confidentialite']) {
      await page.goto(path)
      await expect(page).toHaveURL(new RegExp(path))
      await expect(T(page, 'auth.login.screen')).toHaveCount(0)
    }
    for (const path of [`/nids/${ids.nestBruno}`, '/admin']) {
      await page.goto(path)
      await expect(page).toHaveURL(/\/connexion\?suite=/)
      await expect(T(page, 'auth.login.screen')).toBeVisible()
    }
    expect(mock.snapshotCalls).toEqual([])
  })

  await step('P45.02', 'Observateur : /admin refusé, aucun JS d’administration', async () => {
    await signIn(page, 'obs_alice')
    scripts.length = 0
    await page.goto('/admin')
    await expect(T(page, 'admin.forbidden')).toBeVisible()
    expect(scripts.filter((u) => /admin/i.test(u))).toEqual([])
  })

  const nest = mock.state.nests.find((n: { id: string }) => n.id === ids.nestBruno)
  await step('P45.03', 'Observateur : le lieu-dit d’un nid ne donne rien', async () => {
    await page.goto('/carte')
    await page.keyboard.press('Control+k')
    await T(page, 'palette.input').pressSequentially(nest.lieu_dit)
    await expect(T(page, 'palette.empty')).toBeVisible()
    await expect(page.locator('[data-testid^="palette.result."]')).toHaveCount(0)
    await page.keyboard.press('Escape')
    await logout(page)
  })

  await step('P45.04', 'Coordinatrice : le lieu-dit trouve le nid', async () => {
    await signIn(page, 'coord_chloe', { next: '/carte' })
    await page.keyboard.press('Control+k')
    await T(page, 'palette.input').pressSequentially(nest.lieu_dit)
    await expect(T(page, 'palette.result.0')).toContainText('Nid')
    await page.keyboard.press('Escape')
  })

  await step('P45.05', 'Coordinatrice : nid hors secteur flouté', async () => {
    const outside = mock.state.nests.find((n: Rec) => !n.deleted_at && !chloe.coordinator_sector_ids.includes(n.sector_id) && n.author_id !== chloe.id)
    await page.goto(`/nids/${outside.id}`)
    await expect(T(page, 'nest.precision')).toContainText(/floutée/)
    await expect(T(page, 'nest.export_exact')).toHaveCount(0)
    await expect(T(page, 'nest.farmer_contact')).toHaveCount(0)
  })

  await step('P45.06', 'Export CSV des tableaux : ni contact, ni coordonnées exactes floutées', async () => {
    for (const [path, kind] of [['/nids', 'nests'], ['/observations', 'observations']] as const) {
      await page.goto(path)
      await expect(T(page, 'grid')).toBeVisible()
      await expect(T(page, 'grid.rowcount')).not.toContainText(/^0/)
      const file = await download(page, () => T(page, 'grid.export_csv').click())
      expect(file.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.csv$/)
      const text = readText(file.path)
      expect(parseCsv(text).length).toBeGreaterThan(1)
      const hidden = blurredFor(kind)
      expect(hidden.length).toBeGreaterThan(0)
      expect(leaks(text, fixtures.farmerContacts, hidden), `${path}.csv`).toEqual([])
      const header = parseCsv(text)[0]!
      expect(header.some((h) => /remarque|notes?/i.test(h)) && kind === 'nests').toBe(false)
    }
  })

  await step('P45.06b', 'Export CSV de la sélection depuis la carte', async () => {
    await page.goto('/carte')
    await T(page, 'ws.tab.nests').click()
    await T(page, 'grid.select_all').check()
    const file = await download(page, () => T(page, 'ws.actions.export_csv').click())
    expect(file.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.csv$/)
    expect(leaks(readText(file.path), fixtures.farmerContacts, blurredFor('nests'))).toEqual([])
  })

  await step('P45.08', 'Admin avec 2FA : journal des accès exacts', async () => {
    await logout(page)
    await signIn(page, 'admin_dan', { code: TOTP })
    await page.goto('/admin/journal')
    await T(page, 'admin.audit.tab.access').click()
    await expect(T(page, 'admin.audit.row.0')).toBeVisible()
    await expect(page.locator('[data-testid^="admin.audit.row."]').filter({ hasText: 'coord_chloe' }).first()).toBeVisible()
  })
})

test.describe('admin sans 2FA', () => {
  test.use({ mockOptions: { loggedIn: false, mfa: false } })
  test('P45 Administrateur sans double authentification @web-mock', async ({ page, mock, step }) => {
    await step('P45.07', 'Page « Double authentification requise »', async () => {
      await signIn(page, 'admin_dan')
      await expect(T(page, 'sidebar.group.admin')).toBeVisible()
      await page.goto('/admin')
      await expect(T(page, 'admin.mfa_required')).toBeVisible()
      await expect(T(page, 'admin.mfa_required.enable')).toBeVisible()
      expect(mock.user.mfaSession ?? false).toBeFalsy()
      await expect(T(page, 'admin.summary.pending')).toHaveCount(0)
    })
  })
})
