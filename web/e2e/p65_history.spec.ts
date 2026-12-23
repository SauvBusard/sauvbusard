import type { Page } from '@playwright/test'
import { test, expect } from './support/step'
import { tid } from './support/web'
import { ids } from './support/seed'
import { call, token } from './support/card'
import { freshTotp, login, logout } from './support/real'

const input = (page: Page, id: string) => page.locator(`input[data-testid="${id}"], textarea[data-testid="${id}"], [data-testid="${id}"] input, [data-testid="${id}"] textarea`).first()
const today = () => {
  const [d, m, y] = new Intl.DateTimeFormat('fr-FR', { timeZone: 'Europe/Paris', day: '2-digit', month: '2-digit', year: 'numeric' }).format(new Date()).split('/')
  return `${d}/${m}/${y}`
}

const OBS = ids.OBS_ALICE_1
const OBS_2 = ids.OBS_ALICE_2
const OBS_3 = ids.OBS_ALICE_3
const NEST = ids.NEST_BRUNO

async function countOf(id: string): Promise<number> {
  const res = await call(`/observations/${id}`, await token('obs_alice'))
  expect(res.status).toBe(200)
  return res.json.count
}

async function writeCount(id: string, count: number): Promise<void> {
  const bearer = await token('obs_alice')
  const current = await call(`/observations/${id}`, bearer)
  const res = await call('/batch', bearer, {
    method: 'POST',
    body: JSON.stringify({ operations: [{ op: 'update', type: 'observation', id, if_match: current.json.updated_at, changes: { count } }] })
  })
  expect(res.status).toBe(200)
  expect(res.json.results[0].status).toBe('applied')
}

async function adminLogin(page: Page, next: string) {
  await login(page, 'admin_dan', { code: await freshTotp(), next })
  await expect(tid(page, 'topbar.account')).toBeVisible()
}

test('P65 Historique des modifications et retour arrière sur le serveur réel @web', async ({ page, step }) => {
  const e = await countOf(OBS)
  const writes: string[] = []
  page.on('request', (r) => {
    if (r.method() !== 'GET' && /\/(versions\/\d+\/restore|admin\/versions\/bulk-revert)/.test(r.url())) writes.push(`${r.method()} ${new URL(r.url()).pathname}`)
  })
  const panel = (id: string) => `/observations?fiche=o:${id}`

  await step('P65.01', 'Observateur : modification de l’effectif puis onglet Historique', async () => {
    await login(page, 'obs_alice', { next: panel(OBS) })
    await expect(tid(page, 'panel.obs')).toBeVisible()
    await tid(page, 'panel.edit').click()
    await expect(tid(page, 'entry.obs.screen')).toBeVisible()
    await input(page, 'entry.obs.count').click()
    await page.keyboard.press('Control+a')
    await input(page, 'entry.obs.count').pressSequentially(String(e + 2))
    await tid(page, 'entry.obs.save').click()
    await expect(tid(page, 'toast').filter({ hasText: 'Observation enregistrée' })).toBeVisible()
    expect(await countOf(OBS)).toBe(e + 2)
    await expect(tid(page, 'panel.obs')).toBeVisible()
    await tid(page, 'history.tab').click()
    await expect(tid(page, 'history.panel')).toBeVisible()
    const latest = tid(page, 'history.item.2')
    await expect(latest).toContainText('Modification')
    await expect(tid(page, 'history.item.2.summary')).toHaveText(`Effectif : ${e} → ${e + 2}`)
    await expect(latest).toContainText('obs_alice')
    await expect(latest).toContainText('via le site')
    await expect(latest).toContainText(new RegExp(`${today()}\\s\\d{2}:\\d{2}`))
    await expect(tid(page, 'history.item.1')).toContainText('Création')
    await expect(tid(page, 'history.revert.1')).toHaveCount(0)
    await expect(tid(page, 'history.revert.2')).toHaveCount(0)
  })

  await step('P65.02', 'Comparer la version 1 avec la version actuelle', async () => {
    await tid(page, 'history.compare.1').click()
    await expect(tid(page, 'history.diff.dialog')).toBeVisible()
    await expect(tid(page, 'history.diff.dialog')).toContainText('Version 1 → version actuelle')
    const row = tid(page, 'history.diff.row.count')
    await expect(row).toContainText('Effectif')
    await expect(row).toContainText(String(e))
    await expect(row).toContainText(String(e + 2))
    await page.keyboard.press('Escape')
    await expect(tid(page, 'history.diff.dialog')).toBeHidden()
    await expect(tid(page, 'history.compare.1')).toBeFocused()
  })

  await step('P65.03', 'Administrateur : confirmation du retour à la version 1 puis annulation', async () => {
    await logout(page)
    await adminLogin(page, panel(OBS))
    await expect(tid(page, 'panel.obs')).toBeVisible()
    await tid(page, 'history.tab').click()
    await expect(tid(page, 'history.item.2')).toBeVisible()
    await tid(page, 'history.revert.1').click()
    await expect(tid(page, 'history.revert.dialog')).toBeVisible()
    await expect(tid(page, 'history.revert.summary')).toContainText(`Effectif : ${e + 2} → ${e}`)
    await expect(input(page, 'history.revert.reason')).toBeVisible()
    await tid(page, 'history.revert.cancel').click()
    await expect(tid(page, 'history.revert.dialog')).toBeHidden()
    expect(writes).toEqual([])
    expect(await countOf(OBS)).toBe(e + 2)
  })

  await step('P65.04', 'Retour à la version 1 avec un motif', async () => {
    await tid(page, 'history.revert.1').click()
    await input(page, 'history.revert.reason').click()
    await input(page, 'history.revert.reason').pressSequentially('Erreur de saisie')
    const restore = page.waitForRequest((r) => r.method() === 'POST' && r.url().endsWith(`/observations/${OBS}/versions/1/restore`))
    await tid(page, 'history.revert.confirm').click()
    const request = await restore
    expect(request.headers()['if-match']).toBe('"2"')
    expect(JSON.parse(request.postData() ?? '{}')).toEqual({ reason: 'Erreur de saisie' })
    await expect(tid(page, 'toast').filter({ hasText: 'Version 1 restaurée' })).toBeVisible()
    await expect(page.locator('body')).toContainText(new RegExp(`· ${e}\\s*ind\\.`))
    const latest = tid(page, 'history.item.3')
    await expect(latest).toContainText('Retour à la version 1')
    await expect(latest).toContainText('admin_dan')
    await expect(latest).toContainText('Erreur de saisie')
    await expect(tid(page, 'history.item.2')).toBeVisible()
    await expect(tid(page, 'history.item.1')).toBeVisible()
    expect(await countOf(OBS)).toBe(e)
  })

  await step('P65.05', 'Écriture concurrente pendant la confirmation : rien n’est écrasé', async () => {
    await tid(page, 'history.revert.2').click()
    await expect(tid(page, 'history.revert.summary')).toContainText(`Effectif : ${e} → ${e + 2}`)
    await writeCount(OBS, e + 5)
    await tid(page, 'history.revert.confirm').click()
    await expect(tid(page, 'history.error')).toContainText('Cet élément a changé entre-temps. L’historique est rechargé : vérifiez avant de recommencer.')
    await expect(tid(page, 'history.revert.dialog')).toBeHidden()
    await expect(tid(page, 'history.item.4')).toBeVisible()
    await expect(tid(page, 'history.item.4.summary')).toHaveText(`Effectif : ${e} → ${e + 5}`)
    expect(await countOf(OBS)).toBe(e + 5)
  })

  await step('P65.06', 'Historique d’un nid : jamais le contact de l’agriculteur', async () => {
    await page.goto(`/nids/${NEST}`)
    const loaded = page.waitForResponse((r) => r.url().includes(`/nests/${NEST}/versions`) && r.request().method() === 'GET')
    await tid(page, 'history.tab').click()
    const body = await (await loaded).text()
    expect(body).not.toContain('Agriculteur Fictif')
    expect(body).not.toContain('farmer_contact')
    await expect(tid(page, 'history.panel')).toBeVisible()
    await expect(tid(page, 'history.item.1')).toContainText('Création')
    await expect(tid(page, 'history.panel')).not.toContainText('Agriculteur')
  })

  await step('P65.07', 'Dernières modifications : filtres membre, type et dates dans l’URL', async () => {
    await page.goto('/admin')
    await tid(page, 'admin.nav.versions').click()
    await expect(tid(page, 'admin.versions.screen')).toBeVisible()
    await tid(page, 'admin.versions.filter.actor').selectOption({ label: 'obs_alice' })
    await tid(page, 'admin.versions.filter.entity').selectOption({ value: 'observation' })
    await input(page, 'admin.versions.filter.from').click()
    await input(page, 'admin.versions.filter.from').pressSequentially(today())
    await input(page, 'admin.versions.filter.to').click()
    await input(page, 'admin.versions.filter.to').pressSequentially(today())
    await expect(tid(page, `admin.versions.row.${OBS}.4`)).toBeVisible()
    await expect(tid(page, `admin.versions.row.${OBS}.2`)).toBeVisible()
    await expect(tid(page, `admin.versions.row.${OBS}.3`)).toHaveCount(0)
    const rows = page.locator('[data-testid^="admin.versions.row."]')
    await expect(rows.first()).toHaveAttribute('data-testid', `admin.versions.row.${OBS}.4`)
    await expect(rows.first()).toContainText('obs_alice')
    await expect(rows.first()).toContainText(`Effectif : ${e} → ${e + 5}`)
    await expect(rows.first()).toContainText('via')
    const url = new URL(page.url())
    expect(url.searchParams.get('membre')).toBeTruthy()
    expect(url.searchParams.get('objet')).toBe('observation')
    expect(url.searchParams.get('du')).toBeTruthy()
    expect(url.searchParams.get('au')).toBeTruthy()
  })

  await step('P65.08', 'Revenir à la version précédente depuis le flux', async () => {
    await tid(page, `admin.versions.revert.${OBS}.4`).click()
    await expect(tid(page, 'history.revert.dialog')).toBeVisible()
    await expect(tid(page, 'history.revert.summary')).toContainText(`Effectif : ${e + 5} → ${e}`)
    await tid(page, 'history.revert.confirm').click()
    await expect(tid(page, 'toast').filter({ hasText: 'Version 3 restaurée' })).toBeVisible()
    await page.getByRole('button', { name: 'Effacer les filtres' }).click()
    const top = page.locator('[data-testid^="admin.versions.row."]').first()
    await expect(top).toHaveAttribute('data-testid', `admin.versions.row.${OBS}.5`)
    await expect(top).toContainText('Retour à la version 3')
    await expect(top).toContainText('admin_dan')
    expect(await countOf(OBS)).toBe(e)
  })

  const e2 = await countOf(OBS_2)
  const e3 = await countOf(OBS_3)
  let previewed = 0

  await step('P65.09', 'Annuler les modifications d’un membre : aperçu sans écriture', async () => {
    await writeCount(OBS_2, e2 + 3)
    await writeCount(OBS_3, e3 + 4)
    await tid(page, 'admin.versions.bulk').click()
    await expect(tid(page, 'admin.versions.bulk.dialog')).toBeVisible()
    await tid(page, 'admin.versions.bulk.member').selectOption({ label: 'obs_alice' })
    await expect(input(page, 'admin.versions.bulk.since')).toHaveValue(today())
    const preview = page.waitForRequest((r) => r.method() === 'POST' && r.url().endsWith('/admin/versions/bulk-revert'))
    await tid(page, 'admin.versions.bulk.preview').click()
    expect(JSON.parse((await preview).postData() ?? '{}')).toMatchObject({ dry_run: true })
    const count = tid(page, 'admin.versions.bulk.count')
    await expect(count).toContainText(/\d+ éléments seront rétablis/)
    previewed = Number(/(\d+) éléments/.exec((await count.innerText()) ?? '')?.[1])
    expect(previewed).toBeGreaterThanOrEqual(2)
    await expect(page.locator('[data-testid^="admin.versions.bulk.item."]')).toHaveCount(previewed)
    await expect(tid(page, 'admin.versions.bulk.list')).toContainText(`Effectif : ${e2 + 3} → ${e2}`)
    await expect(tid(page, 'admin.versions.bulk.list')).toContainText(`Effectif : ${e3 + 4} → ${e3}`)
    expect(await countOf(OBS_2)).toBe(e2 + 3)
    expect(await countOf(OBS_3)).toBe(e3 + 4)
  })

  await step('P65.10', 'Confirmer l’annulation en masse', async () => {
    const run = page.waitForRequest((r) => r.method() === 'POST' && r.url().endsWith('/admin/versions/bulk-revert') && JSON.parse(r.postData() ?? '{}').dry_run === false)
    await tid(page, 'admin.versions.bulk.confirm').click()
    expect(JSON.parse((await run).postData() ?? '{}')).toMatchObject({ dry_run: false, expected_count: previewed })
    await expect(tid(page, 'toast').filter({ hasText: /modifications? annulées?/ })).toBeVisible()
    await expect(tid(page, 'admin.versions.bulk.dialog')).toBeHidden()
    expect(await countOf(OBS_2)).toBe(e2)
    expect(await countOf(OBS_3)).toBe(e3)
    for (const id of [OBS_2, OBS_3]) {
      const row = tid(page, `admin.versions.row.${id}.3`)
      await expect(row).toContainText('Retour à la version 1')
      await expect(row).toContainText('admin_dan')
    }
  })

  await step('P65.11', 'Observateur : /admin/modifications refusé', async () => {
    await logout(page)
    await login(page, 'obs_alice', { next: '/admin/modifications' })
    await expect(tid(page, 'admin.forbidden')).toBeVisible()
    await expect(tid(page, 'admin.versions.screen')).toHaveCount(0)
  })
})
