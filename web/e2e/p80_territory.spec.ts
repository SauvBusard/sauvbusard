import type { Page } from '@playwright/test'
import { test as realTest, expect as realExpect } from './support/step'
import { test, expect, T, TOTP, signIn } from './support/mock'
import { freshTotp, login } from './support/real'
import { tid } from './support/web'
import { editor, mode, openEditor } from './support/sectorEditor'

type Rec = { id: string; departement_code: string; deleted_at: string | null }

const ROZERIEULLES = '49.119, 6.052'
const dep = (page: Page, code: string) => page.locator(`input[data-testid="admin.territory.dep.${code}"]`)
const input = (page: Page, id: string) => page.locator(`input[data-testid="${id}"], textarea[data-testid="${id}"], [data-testid="${id}"] input`).first()

async function logout(page: Page) {
  await T(page, 'topbar.account').click()
  await T(page, 'account.logout').click()
  await expect(T(page, 'auth.login.screen')).toBeVisible()
}

test('P80 Territoire suivi : administration, listes et saisie @web-mock', async ({ page, mock, step }) => {
  const inside = (list: Rec[]) => list.filter((r) => !r.deleted_at && ['54', '55'].includes(r.departement_code))
  const outsideOf = (list: Rec[]) => list.filter((r) => !r.deleted_at && !['54', '55'].includes(r.departement_code))
  const in88 = () => ({ nests: outsideOf(mock.state.nests as Rec[]).length, observations: outsideOf(mock.state.observations as Rec[]).length })

  await step('P80.01', 'Administration : page « Territoire suivi » et territoire actuel', async () => {
    await signIn(page, 'admin_dan', { code: TOTP, next: '/admin/territoire' })
    await expect(T(page, 'admin.territory.screen')).toBeVisible()
    await expect(T(page, 'admin.nav.territory')).toBeVisible()
    await expect(T(page, 'admin.territory.current')).toContainText('Meurthe-et-Moselle, Meuse, Vosges')
    await expect(dep(page, '54')).toBeChecked()
    await expect(dep(page, '57')).not.toBeChecked()
    await expect(T(page, 'admin.territory.save')).toBeDisabled()
  })

  await step('P80.02', 'Recherche d’un département par nom ou par numéro', async () => {
    await T(page, 'admin.territory.search').fill('mar')
    await expect(dep(page, '51')).toBeVisible()
    await expect(dep(page, '52')).toBeVisible()
    await expect(dep(page, '54')).toHaveCount(0)
    await T(page, 'admin.territory.search').fill('88')
    await expect(dep(page, '88')).toBeVisible()
    await expect(dep(page, '51')).toHaveCount(0)
    await T(page, 'admin.territory.search').fill('')
  })

  await step('P80.03', 'Décocher les Vosges : nombre de nids et d’observations qui sortiraient du territoire', async () => {
    await dep(page, '88').uncheck()
    const n = in88()
    expect(n.nests + n.observations).toBeGreaterThan(0)
    await expect(T(page, 'admin.territory.outside')).toContainText(`${n.nests} nid`)
    await expect(T(page, 'admin.territory.outside')).toContainText(`${n.observations} observation`)
    await expect(T(page, 'admin.territory.outside')).toContainText('Rien n’est supprimé')
    await expect(T(page, 'admin.territory.save')).toBeEnabled()
  })

  await step('P80.04', 'Au moins un département reste coché', async () => {
    await dep(page, '55').uncheck()
    await expect(dep(page, '54')).toBeDisabled()
    await expect(dep(page, '54')).toBeChecked()
    await dep(page, '55').check()
    await expect(T(page, 'admin.territory.selected')).toContainText('2 départements sélectionnés')
  })

  await step('P80.05', 'Confirmer : territoire enregistré, journal, aucune donnée supprimée', async () => {
    const total = mock.state.nests.length + mock.state.observations.length
    await T(page, 'admin.territory.save').click()
    await expect(T(page, 'admin.confirm.dialog')).toContainText('Rien n’est supprimé')
    await T(page, 'admin.confirm').click()
    await expect(T(page, 'toast')).toContainText('Territoire suivi enregistré : Meurthe-et-Moselle, Meuse')
    await expect(T(page, 'admin.territory.current')).toContainText('Meurthe-et-Moselle, Meuse')
    await expect(T(page, 'admin.territory.current')).not.toContainText('Vosges')
    expect(mock.state.territory).toEqual(['54', '55'])
    expect(mock.state.nests.length + mock.state.observations.length).toBe(total)
    const event = mock.state.events[0]
    expect(event).toMatchObject({ action: 'territory_updated', target_type: 'territory', detail: { from: ['54', '55', '88'], to: ['54', '55'] } })
    await page.goto('/admin')
    await expect(T(page, 'admin.summary.events')).toContainText('a modifié le territoire suivi')
  })

  await step('P80.06', 'Départements des filtres limités au territoire ; région masquée', async () => {
    await page.goto('/nids')
    await expect(T(page, 'grid')).toBeVisible()
    await T(page, 'filters.add').click()
    await expect(T(page, 'filters.option.add.region')).toHaveCount(0)
    await T(page, 'filters.option.add.departement').click()
    await expect(T(page, 'filters.option.54')).toBeVisible()
    await expect(T(page, 'filters.option.55')).toBeVisible()
    await expect(T(page, 'filters.option.88')).toHaveCount(0)
    await expect(T(page, 'filters.option.57')).toHaveCount(0)
    await page.keyboard.press('Escape')
  })

  await step('P80.07', 'Filtre « Hors territoire » : les nids des Vosges, toujours visibles par défaut', async () => {
    await page.goto('/nids')
    await expect(T(page, 'grid.rowcount')).toContainText(String((mock.state.nests as Rec[]).filter((n) => !n.deleted_at).length))
    await T(page, 'filters.add').click()
    await T(page, 'filters.option.add.outside').click()
    await expect(page).toHaveURL(/hors=1/)
    await expect(T(page, 'grid.rowcount')).toContainText(String(outsideOf(mock.state.nests as Rec[]).length))
    await expect(T(page, 'filters.chip.outside')).toContainText('Hors territoire')
    expect(inside(mock.state.nests as Rec[]).length).toBeGreaterThan(0)
    await page.goto('/observations?hors=1')
    await expect(T(page, 'grid.rowcount')).toContainText(String(outsideOf(mock.state.observations as Rec[]).length))
  })

  await step('P80.08', 'Le filtre « Hors territoire » est réservé aux manageurs et aux administrateurs', async () => {
    await logout(page)
    await signIn(page, 'obs_alice', { next: '/nids' })
    await expect(T(page, 'grid')).toBeVisible()
    await T(page, 'filters.add').click()
    await expect(T(page, 'filters.option.add.departement')).toBeVisible()
    await expect(T(page, 'filters.option.add.outside')).toHaveCount(0)
    await page.keyboard.press('Escape')
    await page.goto('/admin/territoire')
    await expect(T(page, 'admin.forbidden')).toBeVisible()
    await logout(page)
    await signIn(page, 'gest_emma', { code: TOTP, next: '/nids' })
    await T(page, 'filters.add').click()
    await expect(T(page, 'filters.option.add.outside')).toBeVisible()
    await page.keyboard.press('Escape')
    await logout(page)
  })

  await step('P80.09', 'Saisie d’un nid hors territoire : avertissement avant l’enregistrement', async () => {
    await signIn(page, 'obs_alice', { next: '/nids/nouveau' })
    await input(page, 'entry.nest.position').fill(ROZERIEULLES)
    await expect(T(page, 'entry.nest.outside_territory')).toContainText('Hors du territoire suivi : Meurthe-et-Moselle, Meuse')
    await input(page, 'entry.nest.position').fill('48.7, 5.9')
    await expect(T(page, 'entry.nest.outside_territory')).toHaveCount(0)
  })

  await step('P80.10', 'Nid hors territoire : refus du serveur affiché, rien enregistré', async () => {
    await input(page, 'entry.nest.position').fill(ROZERIEULLES)
    await expect(T(page, 'entry.nest.outside_territory')).toBeVisible()
    await input(page, 'entry.nest.species').click()
    await input(page, 'entry.nest.species').pressSequentially('cend')
    await page.keyboard.press('Enter')
    const before = mock.state.nests.length
    await T(page, 'entry.nest.save').click()
    await expect(page.getByRole('alert').or(page.locator('[data-testid="entry.nest.errors"]')).first()).toBeVisible()
    await expect(page.getByText('Hors du territoire suivi : Meurthe-et-Moselle, Meuse. Déplacez le repère')).toBeVisible()
    expect(mock.state.nests.length).toBe(before)
  })

  await step('P80.11', 'Observation hors territoire : avertissement puis refus du serveur', async () => {
    await page.goto('/observations/nouvelle')
    await input(page, 'entry.obs.position').fill(ROZERIEULLES)
    await expect(T(page, 'entry.obs.outside_territory')).toContainText('Hors du territoire suivi : Meurthe-et-Moselle, Meuse')
    await input(page, 'entry.obs.date').fill(new Date().toLocaleDateString('fr-FR'))
    await input(page, 'entry.obs.time').fill('00:00')
    await input(page, 'entry.obs.species').click()
    await input(page, 'entry.obs.species').pressSequentially('cend')
    await page.keyboard.press('Enter')
    const before = mock.state.observations.length
    await page.keyboard.press('Control+Enter')
    await expect(page.getByText('Hors du territoire suivi : Meurthe-et-Moselle, Meuse. Déplacez le repère')).toBeVisible()
    expect(mock.state.observations.length).toBe(before)
    await input(page, 'entry.obs.position').fill('48.7, 5.9')
    await expect(T(page, 'entry.obs.outside_territory')).toHaveCount(0)
  })

  await step('P80.12', 'Sélecteur de commune : seulement les communes du territoire', async () => {
    await page.goto('/nids/nouveau')
    await input(page, 'entry.nest.position').fill('48.7, 5.9')
    await input(page, 'entry.nest.commune').fill('epin')
    await expect(T(page, 'entry.nest.commune.option.88160')).toHaveCount(0)
    await input(page, 'entry.nest.commune').fill('nancy')
    await expect(T(page, 'entry.nest.commune.option.54395')).toBeVisible()
  })

  await step('P80.13', 'Carte : vue initiale ajustée au territoire', async () => {
    await page.goto('/carte')
    await expect(T(page, 'ws.map')).toHaveAttribute('data-ready', 'true', { timeout: 30_000 })
    await expect.poll(() => page.evaluate(() => (window as unknown as { __sbQa: { map: { settled: () => boolean } } }).__sbQa.map.settled())).toBe(true)
    const b = await page.evaluate(() => (window as unknown as { __sbQa: { map: { bounds: () => number[] } } }).__sbQa.map.bounds())
    expect(b[0]).toBeLessThan(5.2)
    expect(b[2]).toBeGreaterThan(7)
    expect(b[3]).toBeGreaterThan(49.4)
    expect(b[3] - b[1]).toBeLessThan(4)
  })

  await step('P80.14', 'Analyse : pas de filtre de région, périmètre « Hors territoire » pour les manageurs', async () => {
    await logout(page)
    await signIn(page, 'admin_dan', { code: TOTP, next: '/analyse' })
    await expect(T(page, 'analysis.screen')).toBeVisible({ timeout: 60_000 })
    await expect(T(page, 'filters.departement')).toBeVisible()
    await expect(T(page, 'filters.region')).toHaveCount(0)
    await expect(T(page, 'filters.departement').locator('option')).toHaveCount(3)
    await T(page, 'filters.outside').selectOption('hors')
    await expect(page).toHaveURL(/hors=1/)
    await expect(T(page, 'filters.departement').locator('option')).toHaveText(['Tous', '88 Vosges'])
  })

  await step('P80.15', 'Rétablir le territoire des trois départements', async () => {
    await page.goto('/admin/territoire')
    await dep(page, '88').check()
    await T(page, 'admin.territory.save').click()
    await T(page, 'admin.confirm').click()
    await expect(T(page, 'admin.territory.current')).toContainText('Meurthe-et-Moselle, Meuse, Vosges')
    expect(mock.state.territory).toEqual(['54', '55', '88'])
  })

  await step('P80.17', 'Éditeur de secteur : départements et communes du territoire seulement, refus d’un code hors territoire', async () => {
    await page.goto('/admin/secteurs')
    await openEditor(page)
    await mode(page, 'dep')
    await expect(editor(page, 'dep.54')).toBeVisible()
    await expect(editor(page, 'dep.88')).toBeVisible()
    await expect(editor(page, 'dep.57')).toHaveCount(0)
    await expect(editor(page, 'dep.75')).toHaveCount(0)
    await mode(page, 'com')
    await editor(page, 'com.search').fill('metz')
    await expect(page.locator('[data-testid^="admin.sectors.editor.com.result."]')).toHaveCount(0)
    await editor(page, 'com.search').fill('nancy')
    await expect(editor(page, 'com.result.54395')).toBeVisible()
  })
})

realTest('P80 Territoire suivi sur le serveur réel @web', async ({ page, step }) => {
  await step('P80.16', 'Réduire le territoire à 54 et 55, retrouver les nids des Vosges, rétablir 54, 55 et 88', async () => {
    await login(page, 'admin_dan', { code: await freshTotp(), next: '/admin/territoire' })
    await realExpect(tid(page, 'admin.territory.screen')).toBeVisible()
    await realExpect(tid(page, 'admin.territory.current')).toContainText('Meurthe-et-Moselle, Meuse, Vosges')
    await page.goto('/nids')
    await realExpect(tid(page, 'grid')).toBeVisible()
    const total = await tid(page, 'grid.rowcount').innerText()
    await page.goto('/admin/territoire')
    await dep(page, '88').uncheck()
    await realExpect(tid(page, 'admin.territory.outside')).toContainText(/\d+ nids?/)
    const outside = (await tid(page, 'admin.territory.outside').innerText()).match(/(\d+) nids?/)![1]!
    realExpect(Number(outside)).toBeGreaterThan(0)
    await tid(page, 'admin.territory.save').click()
    await tid(page, 'admin.confirm').click()
    await realExpect(tid(page, 'admin.territory.current')).not.toContainText('Vosges')
    await page.goto('/nids')
    await realExpect(tid(page, 'grid.rowcount')).toHaveText(total)
    await tid(page, 'filters.add').click()
    await tid(page, 'filters.option.add.outside').click()
    await realExpect(tid(page, 'grid.rowcount')).toContainText(`${outside} nid`)
    await page.goto('/admin/territoire')
    await dep(page, '88').check()
    await tid(page, 'admin.territory.save').click()
    await tid(page, 'admin.confirm').click()
    await realExpect(tid(page, 'admin.territory.current')).toContainText('Meurthe-et-Moselle, Meuse, Vosges')
  })
})
