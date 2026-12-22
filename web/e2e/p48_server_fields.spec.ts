import type { Page } from '@playwright/test'
import { test, expect, T, TOTP, fixtures, signIn } from './support/mock'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { download, readText } from './support/web'
import { makeMedia } from './support/media'
import { BASE_NOW } from './support/mock/fixtures.js'

const ids = fixtures.ids
const input = (page: Page, id: string) => page.locator(`input[data-testid="${id}"], textarea[data-testid="${id}"], [data-testid="${id}"] input, [data-testid="${id}"] textarea`).first()

async function logout(page: Page) {
  await T(page, 'topbar.account').click()
  await T(page, 'account.logout').click()
  await expect(T(page, 'auth.login.screen')).toBeVisible()
}

test('P48 Sessions actives, conflit, corbeille, journal, fiche exacte, quota @web-mock', async ({ page, mock, step }) => {
  const byKey = (key: string) => mock.state.users.find((u: { key: string }) => u.key === key)
  const alice = byKey('alice')
  const bruno = byKey('bruno')

  await step('P48.01', 'Sessions actives : liste, session courante signalée', async () => {
    await signIn(page, 'obs_alice', { next: '/compte/securite' })
    await expect(T(page, 'account.sessions')).toBeVisible()
    await expect(T(page, 'account.sessions.list').locator('tbody tr')).toHaveCount(3)
    await expect(T(page, 'account.sessions.row.0.current')).toHaveText('Cette session')
    await expect(T(page, 'account.sessions.row.1.current')).toHaveCount(0)
    await expect(T(page, 'account.sessions.row.0')).not.toContainText(/\d+\.\d+\.\d+\.\d+/)
  })

  await step('P48.02', 'Déconnecter une autre session', async () => {
    const other = mock.state.sessions[alice.id].find((s: { current: boolean }) => !s.current)
    await T(page, 'account.sessions.row.1.revoke').click()
    await expect(T(page, 'account.sessions.confirm.dialog')).toBeVisible()
    await T(page, 'account.sessions.confirm.ok').click()
    await expect(T(page, 'account.sessions.list').locator('tbody tr')).toHaveCount(2)
    expect(mock.callsTo('DELETE', `/me/sessions/${other.id}`)).toHaveLength(1)
  })

  await step('P48.03', 'Déconnecter les autres sessions : une seule confirmation, la session courante reste', async () => {
    mock.state.sessions[alice.id].push({ id: `s-${alice.id}-4`, current: false, device: 'Safari sur macOS', web: true, created_at: new Date().toISOString(), last_used_at: new Date().toISOString() })
    await page.reload()
    await expect(T(page, 'account.sessions.list').locator('tbody tr')).toHaveCount(3)
    const before = mock.callsTo('DELETE', /^\/me\/sessions\//).length
    await T(page, 'account.sessions.revoke_others').click()
    await T(page, 'account.sessions.confirm.ok').click()
    await expect(T(page, 'account.sessions.list').locator('tbody tr')).toHaveCount(1)
    await expect(T(page, 'account.sessions.revoke_others')).toHaveCount(0)
    expect(mock.callsTo('DELETE', /^\/me\/sessions\//).length - before).toBe(2)
    await expect(T(page, 'account.sessions.row.0.current')).toBeVisible()
  })

  await step('P48.04', 'Déconnecter la session courante : retour à la connexion', async () => {
    await T(page, 'account.sessions.row.0.revoke').click()
    await expect(T(page, 'account.sessions.confirm.dialog')).toContainText('vous serez déconnecté')
    await T(page, 'account.sessions.confirm.ok').click()
    await expect(T(page, 'auth.login.screen')).toBeVisible()
  })

  await step('P48.05', 'Conflit : le dialogue nomme le dernier éditeur', async () => {
    const rec = mock.state.observations.find((o: { author_id: string; deleted_at: string | null }) => o.author_id === alice.id && !o.deleted_at)
    await signIn(page, 'obs_alice', { next: `/observations/${rec.id}/modifier` })
    await expect(T(page, 'entry.obs.screen')).toBeVisible()
    const stamp = new Date(Date.now() + 1000).toISOString()
    rec.updated_at = stamp
    rec.updated_by_id = bruno.id
    await input(page, 'entry.obs.count').fill('11')
    await page.keyboard.press('Control+Enter')
    await expect(T(page, 'conflict.dialog')).toBeVisible()
    await expect(T(page, 'conflict.dialog')).toContainText(`Dernière modification par ${bruno.pseudonym}`)
    await T(page, 'conflict.take_theirs').click()
    await expect(T(page, 'conflict.dialog')).toHaveCount(0)
  })

  await step('P48.06', 'Corbeille : un nid avec visites et poussins l’annonce', async () => {
    const nest = mock.state.nests.find((n: { id: string; deleted_at: string | null }) => !n.deleted_at && mock.state.visits.some((v: { nest_id: string }) => v.nest_id === n.id) && mock.state.chicks.some((c: { nest_id: string }) => c.nest_id === n.id))
    const children = mock.state.visits.filter((v: { nest_id: string }) => v.nest_id === nest.id).length + mock.state.chicks.filter((c: { nest_id: string }) => c.nest_id === nest.id).length
    const author = mock.state.users.find((u: { id: string }) => u.id === nest.author_id)
    nest.deleted_at = new Date().toISOString()
    await logout(page)
    await signIn(page, author.pseudonym, { next: '/corbeille' })
    await expect(T(page, `trash.row.${nest.id}`)).toBeVisible()
    await expect(T(page, `trash.row.${nest.id}.children`)).toHaveText(`avec ${children} visites et poussins`)
    await expect(T(page, `trash.row.${nest.id}`)).not.toContainText(/Nid .*\d{2}:\d{2}/)
    nest.deleted_at = null
    await logout(page)
  })

  await step('P48.07', 'Accueil admin : le plus ancien compte en attente, ton d’avertissement à 7 jours', async () => {
    await signIn(page, 'admin_dan', { code: TOTP, next: '/admin' })
    const waited = 40 + Math.floor((Date.now() - BASE_NOW) / 86_400_000)
    await expect(T(page, 'admin.summary.pending.age')).toHaveText(`Le plus ancien attend depuis ${waited} jours`)
    await expect(T(page, 'admin.summary.pending.age')).toHaveAttribute('data-tone', 'warning')
    for (const u of mock.state.users.filter((x: { status: string; created_at: string }) => x.status === 'pending')) u.created_at = new Date(Date.now() - 2 * 86400000).toISOString()
    await page.reload()
    await expect(T(page, 'admin.summary.pending.age')).toHaveAttribute('data-tone', 'neutral')
    await expect(T(page, 'admin.summary.pending.age')).toHaveText('Le plus ancien attend depuis 2 jours')
  })

  await step('P48.08', 'Secteurs : colonne des nids de la saison', async () => {
    await page.goto('/admin/secteurs')
    for (const s of mock.state.sectors) {
      const count = mock.state.nests.filter((n: { deleted_at: string | null; sector_id: string; season_year: number }) => !n.deleted_at && n.sector_id === s.id && n.season_year === 2026).length
      await expect(T(page, `admin.sectors.row.${s.id}.season_count`)).toHaveText(String(count))
    }
    await expect(page.getByRole('columnheader', { name: /Nids de la saison 2026/ })).toBeVisible()
  })

  await step('P48.09', 'Journal : filtre par type de cible et identifiant', async () => {
    await page.goto('/admin/journal')
    await T(page, 'admin.audit.tab.access').click()
    const nestRow = mock.state.audit.find((e: { entity_type: string }) => e.entity_type === 'nest')
    await T(page, 'admin.audit.filter.target_type').selectOption('nest')
    await expect.poll(() => mock.callsTo('GET', '/admin/audit').at(-1)?.query.entity_type).toBe('nest')
    await expect(T(page, 'admin.audit.row.0')).toContainText('Nid')
    await T(page, 'admin.audit.filter.target_id').fill(nestRow.entity_id)
    await expect.poll(() => mock.callsTo('GET', '/admin/audit').at(-1)?.query.entity_id).toBe(nestRow.entity_id)
    await expect(page).toHaveURL(/journal=acces/)
    await expect(page).toHaveURL(/cible=nest/)
    await expect(page).toHaveURL(new RegExp(`cibleid=${nestRow.entity_id}`))
  })

  await step('P48.10', 'Fiche de nid et d’observation : lien vers le journal de l’élément', async () => {
    await page.goto(`/nids/${ids.nestBruno}`)
    await page.getByRole('button', { name: 'Plus d’actions' }).click()
    await T(page, 'nest.audit_link').click()
    await expect(page).toHaveURL(new RegExp(`/admin/journal\\?.*cible=nest.*cibleid=${ids.nestBruno}`))
    await expect(T(page, 'admin.audit.tab.access')).toHaveAttribute('aria-selected', 'true')
    await expect(T(page, 'admin.audit.filter.target_id')).toHaveValue(ids.nestBruno)
    const obs = mock.state.observations.find((o: { deleted_at: string | null }) => !o.deleted_at)
    await page.goto(`/observations/${obs.id}`)
    await page.getByRole('button', { name: 'Plus d’actions' }).click()
    await T(page, 'obs.audit_link').click()
    await expect(page).toHaveURL(new RegExp(`cible=observation.*cibleid=${obs.id}`))
  })

  await step('P48.11', 'Fiche exacte d’un nid : confirmation mentionnant l’audit, fichier, journal', async () => {
    await page.goto(`/nids/${ids.nestBruno}`)
    await page.getByRole('button', { name: 'Plus d’actions' }).click()
    await T(page, 'nest.export_sheet').click()
    await expect(T(page, 'nest.export_sheet.confirm.dialog')).toContainText('journal d’audit')
    const before = mock.state.audit.length
    const file = await download(page, () => T(page, 'nest.export_sheet.confirm.ok').click())
    expect(file.name).toMatch(/^sauvbusard_fiche-exacte_.+_\d{4}-\d{2}-\d{2}\.csv$/)
    const lines = readText(file.path).replace(/^\uFEFF/, '').split(/\r?\n/).filter(Boolean)
    expect(lines).toHaveLength(2)
    const call = mock.callsTo('GET', '/exports/nests.csv').at(-1)!
    expect(call.query.exact).toBe('true')
    expect(call.query.nest_id).toBe(ids.nestBruno)
    expect(mock.state.audit.length).toBeGreaterThan(before)
  })

  await step('P48.12', 'Fiche exacte absente sur un nid flouté', async () => {
    await logout(page)
    await signIn(page, 'obs_alice')
    const blurred = mock.state.nests.find((n: { author_id: string; sector_id: string | null; deleted_at: string | null }) => !n.deleted_at && n.author_id !== alice.id)
    await page.goto(`/nids/${blurred.id}`)
    await expect(T(page, 'nest.screen')).toBeVisible()
    const more = page.getByRole('button', { name: 'Plus d’actions' })
    if (await more.count()) {
      await more.click()
      await expect(T(page, 'nest.more')).toBeVisible()
    }
    await expect(T(page, 'nest.export_sheet')).toHaveCount(0)
  })

  await step('P48.13', 'Espace de stockage : quota de photos et jauge vidéo', async () => {
    alice.video_bytes_used = 67108864
    alice.photo_bytes_used = 10485760
    await page.goto('/compte/donnees')
    await expect(T(page, 'account.storage')).toBeVisible()
    await expect(T(page, 'account.storage.photo_quota')).toContainText('50')
    await expect(T(page, 'account.storage.photo_usage')).toContainText('10')
    await expect(T(page, 'account.storage.video_usage')).toContainText('64')
  })
})

test('P48 Quota de photos : envoi refusé en français @web-mock', async ({ page, mock, step }) => {
  await signIn(page, 'obs_alice')
  const rec = mock.state.observations.find((o: { author_id: string; deleted_at: string | null }) => o.author_id === mock.state.users.find((u: { key: string }) => u.key === 'alice').id && !o.deleted_at)
  mock.state.photoQuota = 1

  await step('P48.14', 'Quota atteint : message clair, rien d’ajouté', async () => {
    await page.goto(`/observations/${rec.id}/modifier`)
    await expect(T(page, 'entry.obs.screen')).toBeVisible()
    const before = mock.state.photos.length
    await T(page, 'upload.dropzone').locator('input[type=file]').setInputFiles(makeMedia(join(tmpdir(), 'sauvbusard-qa-media')).jpg)
    await expect(T(page, 'upload.item.0.status')).toContainText('Prêt', { timeout: 60_000 })
    await page.keyboard.press('Control+Enter')
    await expect(page.getByText('Quota de photos atteint : supprimez d’anciennes photos (la corbeille compte aussi) puis réessayez.')).toBeVisible()
    expect(mock.state.photos.length).toBe(before)
  })
})
