import { join } from 'node:path'
import type { Page } from '@playwright/test'
import { test as realTest, expect as realExpect } from './support/step'
import { test, expect, T, TOTP, signIn } from './support/mock'
import { dataset } from './support/seed'
import { freshTotp, login } from './support/real'
import { drawShape, editor, mode, openEditor, view } from './support/sectorEditor'

const geojson = join(__dirname, '..', '..', 'qa', 'fixtures', 'secteur_sud.geojson')

const AROUND_NANCY: [number, number][] = [[5.95, 48.55], [6.25, 48.55], [6.25, 48.78], [5.95, 48.78]]

async function save(page: Page) {
  await editor(page, 'save').click()
  await expect(editor(page, 'screen')).toHaveCount(0)
}

async function rowId(page: Page, label: string): Promise<string> {
  const row = page.locator('tr[data-testid^="admin.sectors.row."]').filter({ hasText: label }).first()
  await expect(row).toBeVisible()
  const key = (await row.getAttribute('data-testid'))!
  return key.replace('admin.sectors.row.', '')
}

test('P47 Secteurs et responsables @web-mock', async ({ page, mock, step }) => {
  const bruno = mock.state.users.find((u: { key: string }) => u.key === 'bruno')
  let sudId = ''
  let drawnId = ''
  let depId = ''

  await step('P47.01', 'Secteurs : carte, liste, responsables', async () => {
    await signIn(page, 'admin_dan', { code: TOTP, next: '/admin' })
    await T(page, 'admin.nav.sectors').click()
    await expect(T(page, 'admin.sectors.screen')).toBeVisible()
    await expect(T(page, 'admin.sectors.map')).toBeVisible()
    const first = mock.state.sectors[0]
    await expect(T(page, `admin.sectors.row.${first.id}`)).toContainText(first.name)
    await expect(T(page, `admin.sectors.row.${first.id}`)).toContainText('chloe')
    await expect(T(page, `admin.sectors.row.${first.id}.zone`)).toHaveText('Zone importée (GeoJSON)')
  })

  await step('P47.02', 'Dessiner sur la carte : quatre points, fermer, superficie et chevauchement', async () => {
    await openEditor(page)
    await editor(page, 'name').fill('Dessin Nancy')
    await expect(editor(page, 'save')).toBeDisabled()
    await view(page, 6.1, 48.66, 9.4)
    await drawShape(page, AROUND_NANCY)
    await expect(editor(page, 'area')).toContainText('km²')
    const centre = mock.state.sectors[1]
    await expect(editor(page, `overlap.${centre.id}`)).toContainText(centre.name)
    await expect(editor(page, `overlap.${centre.id}`)).toContainText('créé en premier')
    await expect(editor(page, 'no_overlap')).toHaveCount(0)
    await expect(editor(page, 'save')).toBeEnabled()
  })

  await step('P47.03', 'Déplacer un point, insérer sur un côté, retirer au clavier, annuler', async () => {
    await editor(page, 'points').locator('summary').click()
    await expect(editor(page, 'points').locator('ol li')).toHaveCount(4)
    const before = await editor(page, 'points').locator('ol li').first().innerText()
    const v = await editor(page, 'vertex.0.0').boundingBox()
    await page.mouse.move(v!.x + v!.width / 2, v!.y + v!.height / 2)
    await page.mouse.down()
    await page.mouse.move(v!.x + 30, v!.y - 20, { steps: 6 })
    await page.mouse.up()
    await expect(editor(page, 'points').locator('ol li').first()).not.toHaveText(before)
    await editor(page, 'mid.0.1').click()
    await expect(editor(page, 'points').locator('ol li')).toHaveCount(5)
    await editor(page, 'vertex.0.2').focus()
    await page.keyboard.press('Delete')
    await expect(editor(page, 'points').locator('ol li')).toHaveCount(4)
    await editor(page, 'undo').click()
    await expect(editor(page, 'points').locator('ol li')).toHaveCount(5)
    await editor(page, 'point.0.4.remove').click()
    await expect(editor(page, 'points').locator('ol li')).toHaveCount(4)
  })

  await step('P47.04', 'Enregistrer : la zone dessinée est listée', async () => {
    await save(page)
    drawnId = await rowId(page, 'Dessin Nancy')
    await expect(T(page, `admin.sectors.row.${drawnId}.zone`)).toHaveText('Zone dessinée')
    expect(mock.callsTo('POST', '/sectors').length).toBeGreaterThan(0)
  })

  await step('P47.05', 'Choisir un département : recherche par numéro, nom de la zone, chevauchement', async () => {
    await openEditor(page)
    await editor(page, 'name').fill('Vosges entières')
    await mode(page, 'dep')
    await editor(page, 'dep.search').fill('88')
    await expect(editor(page, 'dep.54')).toHaveCount(0)
    await editor(page, 'dep.88').check()
    await expect(editor(page, 'chip.dep.88')).toContainText('Vosges')
    const sud = mock.state.sectors.find((s: { name: string }) => s.name.startsWith('Vôge'))
    await expect(editor(page, `overlap.${sud.id}`)).toBeVisible()
    await save(page)
    depId = await rowId(page, 'Vosges entières')
    await expect(T(page, `admin.sectors.row.${depId}.zone`)).toHaveText('Département : Vosges')
  })

  await step('P47.06', 'Choisir des communes : recherche par nom et par code postal, plusieurs communes', async () => {
    await openEditor(page)
    await editor(page, 'name').fill('Nancy et Toul')
    await mode(page, 'com')
    await editor(page, 'com.search').fill('nancy')
    await editor(page, 'com.add.54395').click()
    await editor(page, 'com.search').fill('54000')
    await expect(editor(page, 'com.result.54528')).toBeVisible()
    await editor(page, 'com.add.54528').click()
    await expect(editor(page, 'chip.com.54395')).toContainText('Nancy')
    await expect(editor(page, 'chip.com.54528')).toContainText('Toul')
    await expect(editor(page, 'area')).toContainText('km²')
    mock.state.geoDown = true
    await editor(page, 'com.search').fill('lunéville')
    await expect(editor(page, 'com.error')).toContainText('geo.api.gouv.fr')
    mock.state.geoDown = false
    await editor(page, 'com.search').fill('Lunéville')
    await expect(editor(page, 'com.result.54329')).toBeVisible()
    mock.state.geoDown = true
    await editor(page, 'com.add.54329').click()
    await expect(editor(page, 'error')).toContainText('geo.api.gouv.fr')
    await expect(editor(page, 'save')).toBeDisabled()
    mock.state.geoDown = false
    await editor(page, 'retry').click()
    await expect(editor(page, 'area')).toContainText('km²')
    await editor(page, 'chip.com.54329.remove').click()
    await expect(editor(page, 'chip.com.54329')).toHaveCount(0)
    await expect(editor(page, 'area')).toContainText('km²')
    await save(page)
    const id = await rowId(page, 'Nancy et Toul')
    await expect(T(page, `admin.sectors.row.${id}.zone`)).toHaveText('Communes : Nancy, Toul')
  })

  await step('P47.07', 'Rouvrir dans le même mode : département coché, formes dessinées reprises, ajout d’une commune', async () => {
    await T(page, `admin.sectors.edit.${depId}`).click()
    await expect(editor(page, 'screen')).toBeVisible()
    await expect(editor(page, 'name')).toHaveValue('Vosges entières')
    await expect(editor(page, 'chip.dep.88')).toBeVisible()
    await mode(page, 'dep')
    await expect(editor(page, 'dep.88')).toBeChecked()
    await mode(page, 'com')
    await editor(page, 'com.search').fill('Épinal')
    await editor(page, 'com.add.88160').click()
    await save(page)
    await expect(T(page, `admin.sectors.row.${depId}.zone`)).toHaveText('Département : Vosges + Commune : Épinal')
    await T(page, `admin.sectors.edit.${drawnId}`).click()
    await expect(editor(page, 'map')).toHaveAttribute('data-ready', 'true')
    await expect(editor(page, 'chip.drawn.all')).toContainText('1 forme dessinée')
    await expect(editor(page, 'vertex.0.3')).toBeVisible()
    await editor(page, 'back').click()
  })

  await step('P47.08', 'Avancé : importer un GeoJSON, propriété nom', async () => {
    await expect(T(page, 'admin.sectors.import')).toBeHidden()
    await T(page, 'admin.sectors.advanced').locator('summary').click()
    await T(page, 'admin.sectors.import').click()
    await T(page, 'admin.sectors.import.file').locator('input[type=file]').setInputFiles(geojson)
    await T(page, 'admin.sectors.import.name_property').selectOption('nom')
    await T(page, 'admin.sectors.import.save').click()
    await expect(page.getByText('1 secteur importé')).toBeVisible()
    const sud = mock.state.sectors.find((s: { name: string }) => s.name === 'Sud')
    expect(sud).toBeTruthy()
    sudId = sud.id
    await expect(T(page, `admin.sectors.row.${sudId}`)).toContainText('Sud')
  })

  await step('P47.09', 'Ajouter obs_bruno comme responsable du secteur Sud', async () => {
    await T(page, `admin.sectors.coordinators.${sudId}`).click()
    await T(page, `admin.sectors.coordinators.${sudId}.add`).fill('obs_bruno')
    await page.getByRole('option', { name: /obs_bruno/ }).click()
    await T(page, `admin.sectors.coordinators.${sudId}.submit`).click()
    await expect(T(page, `admin.sectors.coordinators.${sudId}.remove.obs_bruno`)).toBeVisible()
    expect(bruno.role).toBe('confirmed_observer')
    expect(bruno.coordinator_sector_ids).toContain(sudId)
    await page.keyboard.press('Escape')
  })

  await step('P47.10', 'Renommer (la zone reste) puis supprimer le secteur', async () => {
    await T(page, `admin.sectors.rename.${sudId}`).click()
    await T(page, `admin.sectors.rename.${sudId}.input`).fill('Sud fictif')
    await T(page, `admin.sectors.rename.${sudId}.save`).click()
    await expect(T(page, `admin.sectors.row.${sudId}`)).toContainText('Sud fictif')
    await T(page, `admin.sectors.rename.${depId}`).click()
    await T(page, `admin.sectors.rename.${depId}.input`).fill('Vosges 2')
    await T(page, `admin.sectors.rename.${depId}.save`).click()
    await expect(T(page, `admin.sectors.row.${depId}.zone`)).toHaveText('Département : Vosges + Commune : Épinal')
    await T(page, `admin.sectors.delete.${sudId}`).click()
    await T(page, 'admin.confirm.typed').fill('Sud fictif')
    await T(page, 'admin.confirm').click()
    await expect(T(page, `admin.sectors.row.${sudId}`)).toHaveCount(0)
  })

  await step('P47.11', 'Fiche utilisateur : grade Observateur vide les secteurs', async () => {
    await T(page, 'admin.nav.users').click()
    await T(page, 'admin.users.search').fill('obs_bruno')
    await T(page, `admin.users.row.${bruno.id}`).click()
    await T(page, 'admin.user.role').selectOption('observer')
    await T(page, 'admin.user.role.save').click()
    await expect.poll(() => bruno.role).toBe('observer')
    expect(bruno.coordinator_sector_ids).toEqual([])
  })

  await step('P47.12', 'Journal : secteurs et rôle', async () => {
    await T(page, 'admin.nav.audit').click()
    await expect(T(page, 'admin.audit.row.0')).toBeVisible()
    const actions = mock.state.events.map((e: { action: string }) => e.action)
    for (const a of ['sector_created', 'sector_updated', 'sector_deleted', 'role_changed']) expect(actions).toContain(a)
    const text = await page.locator('[data-testid^="admin.audit.row."]').allInnerTexts()
    expect(text.join('\n')).toMatch(/secteur/i)
  })
})

const inBox = (lat: number, lon: number, b: [number, number, number, number]) => lon >= b[0] && lon <= b[2] && lat >= b[1] && lat <= b[3]
const countIn = (b: [number, number, number, number], notIn?: [number, number, number, number]) => {
  const keep = (r: { lat: number; lon: number }) => inBox(r.lat, r.lon, b) && !(notIn && inBox(r.lat, r.lon, notIn))
  return { nests: (dataset.nests as { lat: number; lon: number; deleted_at?: string }[]).filter((n) => !n.deleted_at && keep(n)).length, obs: (dataset.observations as { lat: number; lon: number; deleted_at?: string }[]).filter((o) => !o.deleted_at && keep(o)).length }
}
const NORD: [number, number, number, number] = [5.85, 48.85, 6.35, 49.15]

realTest('P47 Secteurs : zone dessinée, départements et communes sur le serveur réel @web', async ({ page, step }) => {
  realTest.setTimeout(240_000)
  await login(page, 'admin_dan', { code: await freshTotp() })
  await realExpect(page.getByTestId('topbar.account')).toBeVisible()
  await page.goto('/admin/secteurs')
  const rows = page.locator('tr[data-testid^="admin.sectors.row."]')
  await realExpect(rows.first()).toBeVisible()
  const base = await rows.count()
  const created: string[] = []

  await step('P47.20', 'Serveur réel : des communes (service des contours simulé), nids comptés, zone réunie', async () => {
    const nancy: [number, number, number, number] = [6.1, 48.65, 6.25, 48.75]
    const laxou: [number, number, number, number] = [6.25, 48.65, 6.4, 48.75]
    const want = countIn([nancy[0], nancy[1], laxou[2], laxou[3]], NORD)
    await openEditor(page)
    await editor(page, 'name').fill('QA communes')
    await mode(page, 'com')
    await editor(page, 'com.search').fill('nancy')
    await editor(page, 'com.add.54395').click()
    await editor(page, 'com.search').fill('54520')
    await editor(page, 'com.add.54329').click()
    await expect(editor(page, 'nests')).toHaveText(String(want.nests))
    await expect(editor(page, 'observations')).toHaveText(String(want.obs))
    await save(page)
    created.push(await rowId(page, 'QA communes'))
    await expect(page.getByTestId(`admin.sectors.row.${created[0]}.zone`)).toHaveText('Communes : Nancy, Laxou')
  })

  await step('P47.21', 'Serveur réel : dessiner une zone, nids et observations comptés avant d’enregistrer', async () => {
    const box: [number, number, number, number] = [5.75, 48.5, 6.05, 48.8]
    const want = countIn(box)
    await openEditor(page)
    await editor(page, 'name').fill('QA dessin')
    await view(page, 5.9, 48.65, 9.2)
    await drawShape(page, [[box[0], box[1]], [box[2], box[1]], [box[2], box[3]], [box[0], box[3]]])
    await expect(editor(page, 'nests')).toHaveText(String(want.nests))
    await expect(editor(page, 'observations')).toHaveText(String(want.obs))
    await expect(editor(page, 'no_overlap')).toBeVisible()
    await save(page)
    created.push(await rowId(page, 'QA dessin'))
    await expect(page.getByTestId(`admin.sectors.row.${created[1]}.zone`)).toHaveText('Zone dessinée')
  })

  await step('P47.22', 'Serveur réel : un département (contour officiel embarqué), chevauchement avec le secteur Nord', async () => {
    await openEditor(page)
    await editor(page, 'name').fill('QA Meurthe-et-Moselle')
    await mode(page, 'dep')
    await editor(page, 'dep.search').fill('meurthe')
    await editor(page, 'dep.54').check()
    await expect(editor(page, 'area')).toContainText('km²')
    await expect(page.locator('[data-testid^="admin.sectors.editor.overlap."]').filter({ hasText: 'Secteur Nord (test)' })).toBeVisible()
    await editor(page, 'dep.search').fill('88')
    await editor(page, 'dep.88').check()
    await save(page)
    created.push(await rowId(page, 'QA Meurthe-et-Moselle'))
    await expect(page.getByTestId(`admin.sectors.row.${created[2]}.zone`)).toHaveText('Départements : Meurthe-et-Moselle, Vosges')
  })

  await step('P47.23', 'Serveur réel : rouvrir dans le même mode, commune inconnue du service refusée sans perdre la saisie', async () => {
    await page.getByTestId(`admin.sectors.edit.${created[0]}`).click()
    await expect(editor(page, 'chip.com.54395')).toBeVisible()
    await expect(editor(page, 'chip.com.54329')).toBeVisible()
    await mode(page, 'com')
    await editor(page, 'com.search').fill('zzzzzz')
    await expect(page.getByText('Aucune commune trouvée.')).toBeVisible()
    await mode(page, 'dep')
    await editor(page, 'dep.55').check()
    await expect(editor(page, 'chip.dep.55')).toContainText('Meuse')
    await editor(page, 'cancel').click()
    await expect(page.getByTestId(`admin.sectors.row.${created[0]}.zone`)).toHaveText('Communes : Nancy, Laxou')
  })

  await step('P47.24', 'Serveur réel : suppression des secteurs créés, la liste revient à son état initial', async () => {
    for (const id of created) {
      await page.getByTestId(`admin.sectors.delete.${id}`).click()
      const name = await page.getByTestId(`admin.sectors.row.${id}`).locator('.rowlink').innerText()
      await page.getByTestId('admin.confirm.typed').fill(name)
      await page.getByTestId('admin.confirm').click()
      await realExpect(page.getByTestId(`admin.sectors.row.${id}`)).toHaveCount(0)
    }
    await realExpect(rows).toHaveCount(base)
  })
})
