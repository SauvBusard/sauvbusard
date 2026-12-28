import type { Page } from '@playwright/test'
import { test, expect, T, fixtures, installMock, signIn } from './support/mock'
import { download, readText } from './support/web'
import { chickAgeDays } from './support/mock/fixtures.js'

const ids = fixtures.ids
const input = (page: Page, id: string) => page.locator(`input[data-testid="${id}"], textarea[data-testid="${id}"], [data-testid="${id}"] input, [data-testid="${id}"] textarea`).first()
const today = () => {
  const d = new Date()
  return `${String(d.getDate()).padStart(2, '0')}/${String(d.getMonth() + 1).padStart(2, '0')}/${d.getFullYear()}`
}

test('P40 Fiche de nid au bureau @web-mock', async ({ page, mock, step, context }) => {
  const nest = () => mock.state.nests.find((n: { id: string }) => n.id === ids.nestBruno)
  const batches = () => mock.callsTo('POST', '/batch')
  await signIn(page, 'coord_chloe', { next: `/nids/${ids.nestBruno}` })

  await step('P40.01', 'En-tête, chronologie, visites, poussins, contact', async () => {
    await expect(T(page, 'nest.screen')).toBeVisible()
    await expect(T(page, 'nest.status')).toBeVisible()
    await expect(T(page, 'nest.next_action')).toContainText('Action conseillée')
    await expect(T(page, 'nest.timeline')).toBeVisible()
    await expect(T(page, 'nest.visits')).toBeVisible()
    await expect(T(page, 'nest.chicks')).toBeVisible()
    await expect(T(page, 'nest.farmer_contact')).toBeVisible()
    await expect(T(page, 'topbar.breadcrumbs')).toContainText('Nids')
  })

  await step('P40.02', 'Transitions permises', async () => {
    await T(page, 'nest.transition').click()
    const options = page.locator('[data-testid^="nest.transition.option."]')
    await expect(options.first()).toBeVisible()
    expect(await options.count()).toBeGreaterThan(0)
    await page.keyboard.press('Escape')
  })

  let visitsBefore = 0
  await step('P40.03', 'Nouvelle visite', async () => {
    visitsBefore = await page.locator('[data-testid^="nest.visits.row."]').count()
    await input(page, 'nest.visits.new.date').fill(today())
    await input(page, 'nest.visits.new.eggs_seen').fill('3')
    await input(page, 'nest.visits.new.chicks_seen').fill('1')
    await page.keyboard.press('Enter')
    await expect(page.locator('[data-testid^="nest.visits.row."]')).toHaveCount(visitsBefore + 1)
    await expect(T(page, 'nest.timeline')).toBeVisible()
    expect(mock.state.visits.filter((v: { nest_id: string }) => v.nest_id === ids.nestBruno).length).toBeGreaterThan(visitsBefore)
  })

  await step('P40.04', 'Nouveau poussin : aperçu de l’âge', async () => {
    const before = await page.locator('[data-testid^="nest.chicks.row."]').count()
    await input(page, 'nest.chicks.new.ring_number').fill('FRP-0200')
    await T(page, 'nest.chicks.new.sex').selectOption({ index: 1 })
    await input(page, 'nest.chicks.new.weight_g').fill('150')
    await input(page, 'nest.chicks.new.wing_mm').fill('98')
    await input(page, 'nest.chicks.new.ringed_on').fill(today())
    const age = chickAgeDays(nest().species, 98)
    await expect(T(page, 'nest.chicks.age_preview')).toHaveText(`${age} jours`)
    await page.keyboard.press('Enter')
    await expect(page.locator('[data-testid^="nest.chicks.row."]')).toHaveCount(before + 1)
    await expect(page.locator('[data-testid^="nest.chicks.row."]').last()).toContainText('FRP-0200')
  })

  await step('P40.05', 'Poids modifié en ligne puis annulé', async () => {
    const chick = mock.state.chicks.find((c: { ring_number: string }) => c.ring_number === 'FRP-0200')
    const cell = T(page, `nest.chicks.cell.${chick.id}.weight_g`)
    await cell.dblclick()
    await T(page, 'grid.editor').fill('160')
    await T(page, 'grid.editor').press('Enter')
    await expect(cell).toHaveText('160')
    await T(page, 'toast.undo').last().click()
    await expect(cell).toHaveText('150')
    expect(chick.weight_g).toBe(150)
  })

  await step('P40.06', 'Fiche complète : culture et œufs', async () => {
    await T(page, 'nest.tab.form').click()
    await T(page, 'nest.form.habitat').selectOption({ label: "Orge d'hiver" })
    await input(page, 'nest.form.eggs_count').fill('12')
    await T(page, 'nest.form.save').click()
    await expect(T(page, 'nest.form.warning')).toContainText('inhabituelle')
    await expect.poll(() => nest().eggs_count).toBe(12)
    expect(nest().habitat).toBe('ORH')
  })

  await step('P40.07', 'Bordereau exact', async () => {
    const file = await download(page, () => T(page, 'nest.export_exact').click())
    expect(file.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.csv$/)
    const lines = readText(file.path).replace(/^\uFEFF/, '').split(/\r?\n/).filter(Boolean)
    expect(lines.length).toBeGreaterThan(1)
    expect(lines[0]).not.toMatch(/agriculteur|farmer|contact/i)
    for (const contact of fixtures.farmerContacts) expect(readText(file.path)).not.toContain(contact)
  })

  await step('P40.08', 'Transition en lot', async () => {
    await page.goto('/nids')
    const protectedNests = mock.state.nests.filter((n: { status: string; sector_id: string; id: string; deleted_at: string | null }) => n.status === 'protected' && n.sector_id === fixtures.ids.sectors.nord && !n.deleted_at).slice(0, 2)
    expect(protectedNests).toHaveLength(2)
    for (const n of protectedNests) await T(page, `grid.check.${n.id}`).check()
    const before = batches().length
    await T(page, 'ws.actions.transition').click()
    await T(page, 'batch_transition.option.fledged').click()
    await T(page, 'batch_transition.apply').click()
    await expect.poll(() => batches().length).toBeGreaterThan(before)
    for (const n of protectedNests) expect(mock.state.nests.find((x: { id: string }) => x.id === n.id).status).toBe('fledged')
  })

  await step('P40.09', 'obs_alice voit un nid d’autrui : position et champs exacts, sans contact', async () => {
    const other = await context.newPage()
    await installMock(other, { state: mock.state, as: 'alice' })
    await other.goto(`/nids/${ids.nestBruno}`)
    await expect(T(other, 'nest.screen')).toBeVisible()
    await expect(T(other, 'nest.screen')).toContainText(nest().national_code)
    await expect(T(other, 'nest.screen')).toContainText(nest().lieu_dit)
    await expect(T(other, 'minimap')).toHaveAttribute('aria-label', 'Position exacte du nid')
    await expect(T(other, 'nest.farmer_contact')).toHaveCount(0)
    await expect(T(other, 'nest.transition')).toHaveCount(0)
    const text = await other.locator('main, body').first().innerText()
    for (const contact of fixtures.farmerContacts) expect(text).not.toContain(contact)
    await other.close()
  })

  await step('P40.10', 'Formulaire de nouveau nid : libellés clairs, codes en petit', async () => {
    await page.goto('/nids/nouveau')
    await expect(T(page, 'entry.nest.screen')).toBeVisible()
    const couple = T(page, 'entry.nest.sheet_type.CPL').locator('xpath=..')
    await expect(couple).toContainText('Couple cantonné (sans œufs ni poussins)')
    await expect(couple.locator('.hint')).toHaveText('CPL')
    await expect(T(page, 'entry.nest.sheet_type').getByText('CPL', { exact: true })).toHaveCount(1)
    await expect(T(page, 'entry.nest.sheet_type.NID').locator('xpath=..').locator('.hint')).toHaveText('NID')
    for (const id of ['entry.nest.nest_type', 'entry.nest.protection_method', 'entry.nest.habitat']) {
      await T(page, id).click()
      const options = page.locator(`[data-testid^="${id}.option."]`)
      await expect(options.first()).toBeVisible()
      const count = await options.count()
      expect(count, id).toBeGreaterThan(3)
      for (let i = 0; i < count; i++) {
        const code = (await options.nth(i).getAttribute('data-testid'))!.split('.option.')[1]!
        const label = (await options.nth(i).locator('.opt-label').innerText()).trim()
        expect(label.toLowerCase(), `${id} ${code}`).not.toBe(code.toLowerCase())
        expect(label.length, `${id} ${code}`).toBeGreaterThan(code.length)
      }
      if (id === 'entry.nest.nest_type') {
        await expect(T(page, `${id}.option.hack`)).toContainText('Élevage au taquet')
        await expect(T(page, `${id}.option.hack`).locator('.hint')).toHaveText('Taquet')
        await expect(T(page, `${id}.option.care_center`)).toContainText('Centre de soins')
        await expect(T(page, `${id}.option.care_center`).locator('.hint')).toHaveText('CDS')
      }
      await page.keyboard.press('Escape')
    }
    await expect(T(page, 'entry.nest.habitat').locator('xpath=ancestor::div[contains(@class,"field")][1]')).toContainText('Type de culture')
    await expect(page.locator('[data-testid="entry.nest.screen"]')).not.toContainText('Milieu de nidification')
  })

  await step('P40.11', '« ? » du type de nid : explication du taquet, clavier', async () => {
    const help = T(page, 'glossary.help.nest_type')
    await expect(help).toHaveAttribute('aria-label', 'Aide : Type de nid')
    await help.focus()
    await page.keyboard.press('Enter')
    const popover = T(page, 'glossary.popover')
    await expect(popover).toBeVisible()
    await expect(popover).toContainText('Élevage au taquet')
    await expect(popover).toContainText('Jeunes placés sur une structure d\'élevage en plein air')
    await expect(T(page, 'glossary.popover.open')).toHaveText('Voir le glossaire')
    await page.keyboard.press('Escape')
    await expect(popover).toHaveCount(0)
    await expect(help).toBeFocused()
    await help.click()
    await expect(help).toHaveAttribute('aria-expanded', 'true')
    await page.keyboard.press('Escape')
    await expect(help).toBeFocused()
  })

  await step('P40.12', 'Fiche d’un nid : type de culture, code INSEE discret', async () => {
    await page.goto(`/nids/${ids.nestBruno}`)
    await expect(T(page, 'nest.screen')).toBeVisible()
    await expect(T(page, 'nest.screen')).toContainText('Type de culture')
    await expect(T(page, 'nest.screen')).toContainText(/INSEE \d{5}/)
    await expect(T(page, 'nest.screen')).not.toContainText('Commune (INSEE)')
    await T(page, 'nest.tab.form').click()
    await expect(T(page, 'nest.form.habitat')).toBeVisible()
    await expect(T(page, 'nest.form')).toContainText('Type de culture')
    expect(await T(page, 'nest.form').locator('label, legend').allInnerTexts()).not.toContain('Culture')
    await expect(T(page, 'glossary.help.habitat')).toBeVisible()
    await T(page, 'glossary.help.protection_method').click()
    await expect(T(page, 'glossary.popover')).toContainText('Cage-traîneau')
    await page.keyboard.press('Escape')
  })

  await step('P40.13', 'Fiche complète : comptage des œufs en deux choix clairs, aide sous chaque champ', async () => {
    await expect(T(page, 'nest.form.laying_code.OBS').locator('xpath=..')).toContainText('Œufs vus et comptés')
    await expect(T(page, 'nest.form.laying_code.DED').locator('xpath=..')).toContainText('Nombre déduit (d\'après les poussins, les coquilles…)')
    const form = T(page, 'nest.form')
    await expect(form).not.toContainText(/\b(OBS|DED)\b/)
    await expect(form).toContainText('Nombre d\'œufs : comment le savez-vous ?')
    await expect(form).toContainText('Jalons : piquets plantés près du nid')
    await expect(form).toContainText('Date de la moisson')
    await expect(form).toContainText('Cause de l\'échec')
    for (const text of await form.locator('label, legend').allInnerTexts()) expect(text.trim(), text).not.toMatch(/^(NID|CPL|OBS|DED|CDS|CAG)$/)
  })

  await step('P40.14', 'Panneau du nid : chronologie, département nommé, pluriels', async () => {
    await page.goto(`/carte?fiche=n%3A${ids.nestBruno}&liste=nids`)
    const panel = T(page, 'panel.nest')
    await expect(panel).toBeVisible()
    await expect(T(page, 'panel.timeline')).toBeVisible()
    await expect(panel).not.toContainText(/œuf\(s\)|poussin\(s\)/)
    await expect(panel).not.toContainText('gestionnaires de contenu')
    await expect(panel.locator('dt', { hasText: 'Département' }).locator('xpath=following-sibling::dd[1]')).toContainText(/[A-Za-zÀ-ÿ]{3,} \(\d{2}\)/)
    await expect(panel).toContainText(/INSEE \d{5}/)
  })
})
