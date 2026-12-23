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
})
