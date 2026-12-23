import { join } from 'node:path'
import { test, expect, T, TOTP, signIn } from './support/mock'

const geojson = join(__dirname, '..', '..', 'qa', 'fixtures', 'secteur_sud.geojson')

test('P47 Secteurs et responsables @web-mock', async ({ page, mock, step }) => {
  const bruno = mock.state.users.find((u: { key: string }) => u.key === 'bruno')
  let sudId = ''

  await step('P47.01', 'Secteurs : carte, liste, responsables', async () => {
    await signIn(page, 'admin_dan', { code: TOTP, next: '/admin' })
    await T(page, 'admin.nav.sectors').click()
    await expect(T(page, 'admin.sectors.screen')).toBeVisible()
    await expect(T(page, 'admin.sectors.map')).toBeVisible()
    const first = mock.state.sectors[0]
    await expect(T(page, `admin.sectors.row.${first.id}`)).toContainText(first.name)
    await expect(T(page, `admin.sectors.row.${first.id}`)).toContainText('chloe')
  })

  await step('P47.02', 'Importer un GeoJSON : propriété nom', async () => {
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

  await step('P47.03', 'Ajouter obs_bruno comme responsable du secteur Sud', async () => {
    await T(page, `admin.sectors.coordinators.${sudId}`).click()
    await T(page, `admin.sectors.coordinators.${sudId}.add`).fill('obs_bruno')
    await page.getByRole('option', { name: /obs_bruno/ }).click()
    await T(page, `admin.sectors.coordinators.${sudId}.submit`).click()
    await expect(T(page, `admin.sectors.coordinators.${sudId}.remove.obs_bruno`)).toBeVisible()
    expect(bruno.role).toBe('confirmed_observer')
    expect(bruno.coordinator_sector_ids).toContain(sudId)
    await page.keyboard.press('Escape')
  })

  await step('P47.04', 'Renommer puis supprimer le secteur', async () => {
    await T(page, `admin.sectors.rename.${sudId}`).click()
    await T(page, `admin.sectors.rename.${sudId}.input`).fill('Sud fictif')
    await T(page, `admin.sectors.rename.${sudId}.save`).click()
    await expect(T(page, `admin.sectors.row.${sudId}`)).toContainText('Sud fictif')
    await T(page, `admin.sectors.delete.${sudId}`).click()
    await T(page, 'admin.confirm.typed').fill('Sud fictif')
    await T(page, 'admin.confirm').click()
    await expect(T(page, `admin.sectors.row.${sudId}`)).toHaveCount(0)
  })

  await step('P47.05', 'Fiche utilisateur : grade Observateur vide les secteurs', async () => {
    await T(page, 'admin.nav.users').click()
    await T(page, 'admin.users.search').fill('obs_bruno')
    await T(page, `admin.users.row.${bruno.id}`).click()
    await T(page, 'admin.user.role').selectOption('observer')
    await T(page, 'admin.user.role.save').click()
    await expect.poll(() => bruno.role).toBe('observer')
    expect(bruno.coordinator_sector_ids).toEqual([])
  })

  await step('P47.06', 'Journal : secteurs et rôle', async () => {
    await T(page, 'admin.nav.audit').click()
    await expect(T(page, 'admin.audit.row.0')).toBeVisible()
    const actions = mock.state.events.map((e: { action: string }) => e.action)
    for (const a of ['sector_created', 'sector_updated', 'sector_deleted', 'role_changed']) expect(actions).toContain(a)
    const text = await page.locator('[data-testid^="admin.audit.row."]').allInnerTexts()
    expect(text.join('\n')).toMatch(/secteur/i)
  })
})
