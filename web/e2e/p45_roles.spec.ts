import type { Page } from '@playwright/test'
import { test, expect, T, TOTP, fixtures, signIn } from './support/mock'
import { download, readText } from './support/web'
import { leaks, parseCsv } from './support/csv'

const ids = fixtures.ids

type Rec = { id: string; lat: number; lon: number; author_id: string; sector_id: string | null; sensitive?: boolean; deleted_at: string | null; lieu_dit?: string | null }

async function logout(page: Page) {
  await T(page, 'topbar.account').click()
  await T(page, 'account.logout').click()
  await expect(T(page, 'auth.login.screen')).toBeVisible()
}

test('P45 Rôles, accès réservé aux membres vérifiés et accès au bureau @web-mock', async ({ page, mock, step }) => {
  const chloe = mock.state.users.find((u: { key: string }) => u.key === 'chloe')
  const scripts: string[] = []
  page.on('request', (r) => {
    if (r.resourceType() === 'script') scripts.push(r.url())
  })
  const foreignFor = (kind: 'nests' | 'observations'): Rec[] =>
    (mock.state[kind] as Rec[]).filter((r) => !r.deleted_at && (kind === 'nests' || r.sensitive) && r.author_id !== chloe.id && !chloe.coordinator_sector_ids.includes(r.sector_id))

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

  await step('P45.02', 'Observateur confirmé : /admin refusé, aucun JS d’administration', async () => {
    await signIn(page, 'obs_alice')
    scripts.length = 0
    await page.goto('/admin')
    await expect(T(page, 'admin.forbidden')).toBeVisible()
    expect(scripts.filter((u) => /admin/i.test(u))).toEqual([])
  })

  const nest = mock.state.nests.find((n: { id: string }) => n.id === ids.nestBruno)
  await step('P45.03', 'Observateur confirmé : le lieu-dit d’un nid trouve le nid', async () => {
    await page.goto('/carte')
    await page.keyboard.press('Control+k')
    await T(page, 'palette.input').pressSequentially(nest.lieu_dit)
    await expect(T(page, 'palette.result.0')).toContainText('Nid')
    await page.keyboard.press('Escape')
    await logout(page)
  })

  await step('P45.04', 'Responsable de secteur : le lieu-dit trouve le nid', async () => {
    await signIn(page, 'coord_chloe', { next: '/carte' })
    await page.keyboard.press('Control+k')
    await T(page, 'palette.input').pressSequentially(nest.lieu_dit)
    await expect(T(page, 'palette.result.0')).toContainText('Nid')
    await page.keyboard.press('Escape')
  })

  await step('P45.05', 'Responsable de secteur : nid hors secteur exact, sans contact', async () => {
    const outside = foreignFor('nests')[0] as Rec & { national_code: string }
    await page.goto(`/nids/${outside.id}`)
    await expect(T(page, 'nest.screen')).toContainText(outside.national_code)
    await expect(T(page, 'nest.screen')).toContainText(outside.lieu_dit!)
    await expect(T(page, 'minimap')).toHaveAttribute('aria-label', 'Position exacte du nid')
    await expect(T(page, 'nest.export_exact')).toHaveCount(0)
    await expect(T(page, 'nest.farmer_contact')).toHaveCount(0)
    await expect(T(page, 'nest.edit')).toHaveCount(0)
  })

  await step('P45.06', 'Export CSV des tableaux : aucun contact', async () => {
    for (const [path, kind] of [['/nids', 'nests'], ['/observations', 'observations']] as const) {
      await page.goto(path)
      await expect(T(page, 'grid')).toBeVisible()
      await expect(T(page, 'grid.rowcount')).not.toContainText(/^0/)
      const file = await download(page, () => T(page, 'grid.export_csv').click())
      expect(file.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.csv$/)
      const text = readText(file.path)
      expect(parseCsv(text).length).toBeGreaterThan(1)
      expect(foreignFor(kind).length).toBeGreaterThan(0)
      expect(leaks(text, fixtures.farmerContacts), `${path}.csv`).toEqual([])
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
    expect(leaks(readText(file.path), fixtures.farmerContacts)).toEqual([])
  })

  await step('P45.08', 'Admin avec 2FA : journal des téléchargements', async () => {
    await logout(page)
    await signIn(page, 'admin_dan', { code: TOTP })
    await page.goto('/admin/journal')
    await T(page, 'admin.audit.tab.downloads').click()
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
