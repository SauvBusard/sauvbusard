import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import type { Page } from '@playwright/test'
import { test, expect, T, fixtures, signIn } from './support/mock'

const ids = fixtures.ids
const input = (page: Page, id: string) => page.locator(`input[data-testid="${id}"], textarea[data-testid="${id}"], [data-testid="${id}"] input, [data-testid="${id}"] textarea`).first()
const today = () => {
  const d = new Date()
  return `${String(d.getDate()).padStart(2, '0')}/${String(d.getMonth() + 1).padStart(2, '0')}/${d.getFullYear()}`
}
const serie = readFileSync(join(process.env.QA_SEED_DIR ?? '', '..', 'fixtures', 'serie.tsv'), 'utf8')

test('P39 Saisie au bureau, modification en ligne, lots, annulation, conflit @web-mock', async ({ page, mock, step }) => {
  const alice = mock.state.users.find((u: { key: string }) => u.key === 'alice')
  const batches = () => mock.callsTo('POST', '/batch')
  let created = ''
  await signIn(page, 'obs_alice', { next: '/observations' })

  await step('P39.01', 'Touche n : nouvelle observation', async () => {
    await expect(T(page, 'grid')).toBeVisible()
    await T(page, 'grid').focus()
    await page.keyboard.press('n')
    await expect(page).toHaveURL(/\/observations\/nouvelle/)
    await expect(T(page, 'entry.obs.screen')).toBeVisible()
    await expect(input(page, 'entry.obs.position')).toBeFocused()
  })

  await step('P39.02', 'Clic sur la carte du formulaire', async () => {
    const box = (await T(page, 'entry.obs.map').boundingBox())!
    await expect(T(page, 'entry.obs.map')).toHaveAttribute('data-ready', 'true')
    await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2)
    await expect(input(page, 'entry.obs.position')).toHaveValue(/^-?\d+\.\d{5}, -?\d+\.\d{5}$/)
  })

  await step('P39.03', 'Coordonnées DMS collées', async () => {
    await input(page, 'entry.obs.position').fill(`48°40'48"N 5°53'24"E`)
    await expect(T(page, 'entry.obs.position.preview')).toHaveText('48,68000 N · 5,89000 E')
  })

  await step('P39.04', 'Heure vide : résumé d’erreurs', async () => {
    await input(page, 'entry.obs.date').fill(today())
    await page.keyboard.press('Control+Enter')
    await expect(T(page, 'entry.obs.errors')).toContainText('Indiquez l’heure')
    await T(page, 'entry.obs.errors').getByRole('link', { name: /Heure/ }).click()
    await expect(input(page, 'entry.obs.time')).toBeFocused()
  })

  await step('P39.05', 'Enregistrer et nouvelle', async () => {
    await input(page, 'entry.obs.time').fill('00:00')
    await input(page, 'entry.obs.species').click()
    await input(page, 'entry.obs.species').pressSequentially('cend')
    await expect(page.getByRole('option').first()).toBeVisible()
    await page.keyboard.press('Enter')
    await expect(input(page, 'entry.obs.species')).toHaveValue(/cendr/i)
    await expect(page.getByRole('option')).toHaveCount(0)
    const picker = T(page, 'entry.obs.behaviour')
    const list = T(page, 'entry.obs.behaviour.list')
    await expect(picker).toContainText('Vu en période de nidification · 1')
    await expect(list).toBeHidden()
    await picker.click()
    await expect(list).toBeVisible()
    await expect(list).toContainText('Nidification certaine')
    await expect(list).toContainText('Passage de proie')
    await expect(list).toContainText('Le mâle apporte une proie')
    await expect(list.getByTestId(/^glossary\.help\./)).toHaveCount(0)
    await expect(T(page, 'entry.obs.behaviour.option.1')).toHaveAttribute('aria-selected', 'true')
    await T(page, 'entry.obs.behaviour.option.5').click()
    await expect(list).toBeHidden()
    await expect(picker).toContainText('Passage de proie · 5')
    await expect(picker).toBeFocused()
    await page.keyboard.press('Enter')
    await expect(list).toBeFocused()
    await page.keyboard.press('ArrowUp')
    await page.keyboard.press('Enter')
    await expect(picker).toContainText('Construction du nid · 4')
    await page.keyboard.press('Enter')
    await page.keyboard.press('ArrowUp')
    await page.keyboard.press('Escape')
    await expect(list).toBeHidden()
    await expect(picker).toContainText('· 4')
    await picker.click()
    for (const code of [6, 7, 8]) await expect(T(page, `entry.obs.behaviour.option.${code}`)).toHaveCount(0)
    await T(page, 'entry.obs.behaviour.option.5').click()
    await expect(T(page, 'entry.obs.nest_probable')).toContainText('Nidification certaine : un nid est sans doute proche.')
    await expect(T(page, 'entry.obs.nest_probable')).not.toContainText('sensible')
    await expect(T(page, 'entry.obs.nest_link')).toHaveCount(1)
    await expect(T(page, 'entry.obs.nest_link')).toHaveText('Créer une fiche de nid')
    await expect(T(page, 'entry.obs.nest_link')).toHaveAttribute('href', /\/nids\/nouveau\?espece=\w+&lat=[\d.]+&lon=[\d.]+&date=\d{4}-\d{2}-\d{2}/)
    await T(page, 'entry.obs.tag_status.option.read').locator('xpath=..').click()
    await expect(T(page, 'entry.obs.tag_status.option.read')).toBeChecked()
    await input(page, 'entry.obs.wing_tag_code').fill('r12')
    await expect(input(page, 'entry.obs.wing_tag_code')).toHaveValue('R12')
    await page.keyboard.press('Control+Shift+Enter')
    await expect(T(page, 'toast').filter({ hasText: 'Observation enregistrée' })).toBeVisible()
    created = mock.state.observations.at(-1).id
    expect(mock.state.observations.at(-1).wing_tag_code).toBe('R12')
    await expect(input(page, 'entry.obs.date')).toHaveValue(today())
    await expect(input(page, 'entry.obs.species')).not.toHaveValue('')
  })

  await step('P39.06', 'Annuler puis la liste', async () => {
    await T(page, 'entry.obs.cancel').click()
    await expect(page).toHaveURL(/\/observations(\?|$)/)
    await expect(T(page, `grid.row.${created}`)).toBeVisible()
    await expect(page.locator('[data-testid^="grid.row."]').first()).toHaveAttribute('data-row-id', created)
  })

  const rec = () => mock.state.observations.find((o: { id: string }) => o.id === created)
  await step('P39.07', 'Modification en ligne de l’effectif', async () => {
    await T(page, `grid.cell.${created}.count`).dblclick()
    await T(page, 'grid.editor').fill('4')
    await T(page, 'grid.editor').press('Enter')
    await expect(T(page, `grid.cell.${created}.count`)).toHaveText('4')
    await expect(T(page, 'toast.undo')).toBeVisible()
    expect(rec().count).toBe(4)
  })

  await step('P39.08', 'Ctrl+Z annule la modification', async () => {
    await page.locator('body').click({ position: { x: 700, y: 20 } })
    await page.keyboard.press('Control+z')
    await expect(T(page, `grid.cell.${created}.count`)).toHaveText('1')
    expect(rec().count).toBe(1)
    const ops = batches().flatMap((c: { body: { operations: { op: string; id: string; changes?: { count?: number } }[] } }) => c.body.operations)
    expect(ops.filter((o: { id: string; changes?: { count?: number } }) => o.id === created && o.changes?.count === 1)).toHaveLength(1)
  })

  await step('P39.09', 'Conflit 412 : prendre la valeur actuelle', async () => {
    rec().count = 7
    rec().updated_at = new Date(Date.now() + 1000).toISOString()
    await T(page, `grid.cell.${created}.count`).dblclick()
    await T(page, 'grid.editor').fill('5')
    await T(page, 'grid.editor').press('Enter')
    await expect(T(page, 'conflict.dialog')).toBeVisible()
    await expect(T(page, 'conflict.dialog')).toContainText('modifiée sur un autre appareil')
    await expect(T(page, 'conflict.dialog')).toContainText('5')
    await expect(T(page, 'conflict.dialog')).toContainText('7')
    await T(page, 'conflict.take_theirs').click()
    await expect(T(page, `grid.cell.${created}.count`)).toHaveText('7')
    expect(rec().count).toBe(7)
  })

  await step('P39.10', 'Modification en lot : sexe Femelle', async () => {
    const mineIds: string[] = mock.state.observations.filter((o: { author_id: string; deleted_at: string | null; sex: string }) => o.author_id === alice.id && !o.deleted_at && o.sex !== 'female').slice(0, 3).map((o: { id: string }) => o.id)
    for (const id of mineIds) await T(page, `grid.check.${id}`).check()
    const before = batches().length
    await T(page, 'ws.actions.edit_field').click()
    await T(page, 'batch_edit.field').selectOption('sex')
    await T(page, 'batch_edit.value').selectOption('female')
    await expect(T(page, 'batch_edit.preview')).toContainText('3 observations')
    await expect(T(page, 'batch_edit.preview')).toContainText('Femelle')
    await T(page, 'batch_edit.apply').click()
    await expect.poll(() => batches().length).toBe(before + 1)
    for (const id of mineIds) expect(mock.state.observations.find((o: { id: string }) => o.id === id).sex).toBe('female')
    await T(page, 'ws.actions.clear').click()
  })

  await step('P39.11', 'Observation d’autrui : corbeille désactivée', async () => {
    const bruno = mock.state.users.find((u: { key: string }) => u.key === 'bruno')
    const foreign = mock.state.observations.find((o: { author_id: string; deleted_at: string | null }) => o.author_id === bruno.id && !o.deleted_at).id
    const mineId = mock.state.observations.find((o: { author_id: string; deleted_at: string | null }) => o.author_id === alice.id && !o.deleted_at).id
    await T(page, `grid.check.${mineId}`).check()
    await T(page, `grid.check.${foreign}`).check()
    await expect(T(page, 'ws.selection.count')).toContainText('2 sélectionnés')
    await expect(T(page, 'ws.actions.trash')).toBeDisabled()
    await T(page, 'ws.actions.trash').hover({ force: true })
    await expect(page.getByText(/1 élément ne vous appartient pas/)).toBeVisible()
    await T(page, 'ws.actions.clear').click()
  })

  await step('P39.12', 'Corbeille puis annulation', async () => {
    const two: string[] = mock.state.observations.filter((o: { author_id: string; deleted_at: string | null }) => o.author_id === alice.id && !o.deleted_at).slice(0, 2).map((o: { id: string }) => o.id)
    for (const id of two) await T(page, `grid.check.${id}`).check()
    await page.keyboard.press('Delete')
    await T(page, 'confirm.ok').click()
    for (const id of two) await expect(T(page, `grid.row.${id}`)).toHaveCount(0)
    for (const id of two) expect(mock.state.observations.find((o: { id: string }) => o.id === id).deleted_at).toBeTruthy()
    await page.getByRole('status').filter({ hasText: 'à la corbeille' }).getByTestId('toast.undo').click()
    for (const id of two) await expect(T(page, `grid.row.${id}`)).toBeVisible()
    for (const id of two) expect(mock.state.observations.find((o: { id: string }) => o.id === id).deleted_at).toBeFalsy()
  })

  await step('P39.13', 'Saisie en série : collage', async () => {
    await page.goto('/observations/serie')
    await T(page, 'series.paste_open').click()
    await T(page, 'series.paste').fill(serie)
    await T(page, 'series.paste.apply').click()
    await expect(T(page, 'series.grid')).toBeVisible()
    await expect(T(page, 'series.summary')).toContainText('3 valides')
    await expect(T(page, 'series.summary')).toContainText('2 en erreur')
    for (const i of [0, 1, 4]) await expect(T(page, `series.row.${i}.status`)).toHaveAttribute('data-state', 'ok')
    for (const i of [2, 3]) await expect(T(page, `series.row.${i}.status`)).toHaveAttribute('data-state', 'error')
    await expect(T(page, 'series.summary')).toHaveAttribute('title', /Indiquez l’heure/)
    await expect(T(page, 'series.summary')).toHaveAttribute('title', /BSM/)
  })

  await step('P39.14', 'Correction groupée et enregistrement', async () => {
    await T(page, 'series.fix').click()
    await input(page, 'series.cell.2.time').fill('11:15')
    const before = mock.state.observations.length
    await T(page, 'series.save').click()
    await expect.poll(() => mock.state.observations.length).toBe(before + 5)
    const added = mock.state.observations.slice(before)
    expect(added.map((o: { species: string }) => o.species).sort()).toEqual(['aeruginosus', 'cyaneus', 'cyaneus', 'pygargus', 'pygargus'])
    await expect(page).toHaveURL(/\/observations(\?|$)/)
    await expect(T(page, 'toast').last()).toContainText('5 observations')
  })

  await step('P39.14b', 'L’aide de la saisie en série accepte « Lu »', async () => {
    await page.goto('/observations/serie')
    await T(page, 'series.paste_open').click()
    await T(page, 'series.paste').fill('Date\tHeure\tLatitude\tLongitude\tEspèce\tMarquage\n14/06/2026\t09:32\t48,68000\t5,89000\tBusard cendré\tLu')
    await T(page, 'series.paste.apply').click()
    await expect(T(page, 'series.summary')).toContainText('1 valide', { timeout: 3000 })
  })

  await step('P39.15', 'Nouveau nid', async () => {
    await page.goto('/nids/nouveau')
    await input(page, 'entry.nest.position').fill('48.7, 5.9')
    await expect(input(page, 'entry.nest.commune')).toHaveValue('Toul (54200)')
    await expect(T(page, 'entry.nest.commune.detail')).toHaveText('Meurthe-et-Moselle · Grand Est · INSEE 54528')
    await expect(T(page, 'entry.nest.commune.auto')).toBeVisible()
    await expect(input(page, 'entry.nest.commune_insee')).toHaveCount(0)
    await expect(input(page, 'entry.nest.lieu_dit')).toHaveValue('le Pont de Ferrage')
    await expect(input(page, 'entry.nest.local_code')).toHaveValue(/^Toul-\d\d-\d+$/)
    await input(page, 'entry.nest.species').click()
    await input(page, 'entry.nest.species').pressSequentially('cend')
    await page.keyboard.press('Enter')
    const before = mock.state.nests.length
    await T(page, 'entry.nest.save').click()
    await expect(T(page, 'toast')).toContainText('Nid enregistré')
    await expect.poll(() => mock.state.nests.length).toBe(before + 1)
    const nest = mock.state.nests.at(-1)
    expect(nest.lat).toBeCloseTo(48.7, 5)
    expect(nest.lon).toBeCloseTo(5.9, 5)
    expect(nest.season_year).toBeGreaterThan(2000)
    expect(nest.commune_insee).toBe('54528')
    expect(nest.lieu_dit).toBe('le Pont de Ferrage')
    expect(nest.local_code).toMatch(/^Toul-\d\d-\d+$/)
    await expect(page).toHaveURL(new RegExp(`/nids/${nest.id}`))
  })

  await step('P39.15b', 'Lieu-dit modifié puis position déplacée, hors zone sans requête', async () => {
    const outside: string[] = []
    page.on('request', (r) => {
      if (/geo\.api\.gouv\.fr|data\.geopf\.fr\/geocodage/.test(r.url())) outside.push(r.url())
    })
    await page.goto('/nids/nouveau')
    await input(page, 'entry.nest.position').fill('48.7, 5.9')
    await expect(input(page, 'entry.nest.lieu_dit')).toHaveValue('le Pont de Ferrage')
    await input(page, 'entry.nest.lieu_dit').fill('Mon champ')
    await input(page, 'entry.nest.commune').fill('epin')
    await expect(T(page, 'entry.nest.commune.option.88160')).toContainText('Épinal (88000)')
    await T(page, 'entry.nest.commune.option.88160').click()
    await expect(input(page, 'entry.nest.commune')).toHaveValue('Épinal (88000)')
    await expect(T(page, 'entry.nest.commune.detail')).toContainText('INSEE 88160')
    await expect(T(page, 'entry.nest.commune.auto')).toHaveCount(0)
    await input(page, 'entry.nest.position').fill('48.735, 5.82')
    await expect(T(page, 'entry.nest.place')).toContainText('Lagney (54200)')
    await expect(input(page, 'entry.nest.commune')).toHaveValue('Épinal (88000)')
    await expect(input(page, 'entry.nest.lieu_dit')).toHaveValue('Mon champ')
    await T(page, 'entry.nest.place.fill').click()
    await expect(input(page, 'entry.nest.commune')).toHaveValue('Lagney (54200)')
    await expect(input(page, 'entry.nest.lieu_dit')).toHaveValue('les Plantes')
    await expect(T(page, 'entry.nest.place.fill')).toHaveCount(0)
    await input(page, 'entry.nest.position').fill('48.8566, 2.3522')
    await expect(T(page, 'entry.nest.place.out_of_area')).toBeVisible()
    await expect(T(page, 'entry.nest.place.online')).toBeVisible()
    await expect(input(page, 'entry.nest.commune')).toHaveValue('')
    await T(page, 'entry.nest.commune.manual').click()
    await expect(input(page, 'entry.nest.commune_insee')).toBeVisible()
    expect(outside).toEqual([])
    await T(page, 'entry.nest.cancel').click()
    await T(page, 'confirm.ok').click()
  })

  await step('P39.16', 'Modifier une observation : If-Match', async () => {
    await page.goto(`/observations/${created}/modifier`)
    await input(page, 'entry.obs.count').fill('9')
    await page.keyboard.press('Control+Enter')
    await expect(page).not.toHaveURL(/modifier/)
    const put = mock.callsTo('PUT', `/observations/${created}`).at(-1)!
    expect(put.headers['if-match']).toBeTruthy()
    expect(rec().count).toBe(9)
  })

  await step('P39.17', 'Formulaire de nid : aucun code seul, aide en clair sous chaque champ', async () => {
    await page.goto('/nids/nouveau')
    const form = T(page, 'entry.nest.screen')
    await expect(form).toBeVisible()
    const bare = /^(NID|CPL|OBS|DED|CDS|CAG|CGT|NON|SA|DEG|DEP|JAL|BOT|CEL|INJ|NTM|CANM|AUT)$/
    for (const text of await form.locator('label, legend, h2').allInnerTexts()) expect(text.trim(), text).not.toMatch(bare)
    await expect(form).toContainText('Dans presque tous les cas : « Nid naturel »')
    await expect(form).toContainText('Jalons : piquets plantés près du nid')
    await expect(form).toContainText('Nid cherché au drone')
    await expect(form).not.toContainText(/flout/i)
    await expect(form).toContainText('Position exacte, visible seulement des membres validés.')
    await expect(form).toContainText('Nombre d’œufs')
    await expect(form).toContainText('Poussins (maximum)')
    await expect(form).not.toContainText(/Poussins \(max\)|Drone utilisé/)
    const tips = await page.locator('[data-testid^="glossary.help."]').evaluateAll((els) => els.map((e) => e.getAttribute('data-testid')))
    expect(tips.length).toBeGreaterThan(5)
    expect(new Set(tips).size, tips.join(' ')).toBe(tips.length)
    await expect(form).toContainText('Date de la moisson')
    await T(page, 'entry.nest.protection_method').click()
    for (const text of await page.locator('[data-testid^="entry.nest.protection_method.option."] .opt-label').allInnerTexts()) expect(text.trim(), text).not.toMatch(bare)
    await page.keyboard.press('Escape')
  })

  await step('P39.18', 'Comportement des observations : libellés lisibles sans ouvrir l’aide', async () => {
    await page.goto('/observations/nouvelle')
    const picker = T(page, 'entry.obs.behaviour')
    await expect(picker).toBeVisible()
    await expect(picker).toContainText(/\D{4,} · \d/)
    await expect(page.locator('body')).not.toContainText(/flout/i)
    await picker.click()
    const list = T(page, 'entry.obs.behaviour.list')
    for (const label of ['Hors nidification', 'Nidification possible', 'Nidification probable', 'Nidification certaine', 'Parade ou défense du territoire', 'Jeune volant']) await expect(list).toContainText(label)
    await expect(T(page, 'entry.obs.behaviour.option.9')).toContainText("Jeune de l'année qui vole déjà")
    await page.keyboard.press('Escape')
    await expect(list).toBeHidden()
  })
  await step('P39.19', '390 px : formulaires sans débordement après « Continuer quand même »', async () => {
    await page.setViewportSize({ width: 390, height: 844 })
    for (const path of ['/observations/nouvelle', '/nids/nouveau', '/nids']) {
      await page.goto(path)
      await T(page, 'gate.narrow.continue').click()
      await expect(T(page, 'gate.narrow')).toBeHidden()
      await expect(T(page, path === '/nids' ? 'ws.table' : 'entry.obs.screen').or(T(page, 'entry.nest.screen')).first()).toBeVisible()
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `${path} déborde à 390 px`).toBeLessThanOrEqual(390)
    }
    await page.setViewportSize({ width: 1440, height: 900 })
  })
})
