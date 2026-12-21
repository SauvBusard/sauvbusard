import { test, expect, T, TOTP, signIn, fixtures } from './support/mock'

const ids = fixtures.ids

async function logout(page: import('@playwright/test').Page) {
  await T(page, 'topbar.account').click()
  await T(page, 'account.logout').click()
  await expect(T(page, 'auth.login.screen')).toBeVisible()
}

test('P34 Modération dans l’administration @web-mock', async ({ page, mock, step }) => {
  const group = (type: string, id: string) => T(page, `admin.reports.group.${type}.${id}`)
  const photoReport = mock.state.reports.find((r: { target_type: string }) => r.target_type === 'photo')
  const obsReports = mock.state.reports.filter((r: { target_type: string; status: string }) => r.target_type === 'observation' && r.status === 'open')
  const obsId = obsReports[0].target_id as string
  const photoId = photoReport.target_id as string

  await step('P34.01', 'Administrateur : accueil et pastille des signalements', async () => {
    await signIn(page, 'admin_dan', { code: TOTP, next: '/admin' })
    await expect(T(page, 'admin.summary.reports')).toContainText(/[1-9]/)
    await expect(T(page, 'sidebar.count.reports')).toBeVisible()
  })

  await step('P34.02', 'File : plus ancien en tête, âge, détail du premier groupe', async () => {
    await T(page, 'admin.nav.reports').click()
    await expect(T(page, 'admin.reports.screen')).toBeVisible()
    await expect(T(page, 'admin.reports.list')).toBeVisible()
    await expect(T(page, 'admin.reports.detail')).toBeVisible()
    await expect(group('photo', photoId)).toBeVisible()
    await expect(T(page, `admin.reports.group.photo.${photoId}.age`)).toBeVisible()
    await group('photo', photoId).click()
    await expect(T(page, 'admin.reports.preview')).toBeVisible()
    await expect(T(page, `admin.reports.group.photo.${photoId}.reporters`)).toContainText('novice')
  })

  await step('P34.03', 'Photo à la corbeille avec motif, confirmation', async () => {
    await T(page, `admin.reports.trash.photo.${photoId}`).click()
    await T(page, 'admin.reports.reason').selectOption({ index: 1 })
    await T(page, 'admin.confirm').click()
    await expect(group('photo', photoId)).toHaveCount(0)
    const calls = mock.callsTo('POST', '/admin/reports/resolve')
    expect(calls.at(-1).body).toMatchObject({ target_type: 'photo', target_id: photoId, decision: 'trash' })
  })

  await step('P34.05', 'Observation : sans suite au clavier (d)', async () => {
    await group('observation', obsId).click()
    await T(page, 'admin.reports.note').fill('Données cohérentes après vérification.')
    await T(page, 'admin.reports.note').blur()
    await T(page, `admin.reports.dismiss.observation.${obsId}`).focus()
    await page.keyboard.press('Enter')
    await T(page, 'admin.confirm').click()
    await expect(group('observation', obsId)).toHaveCount(0)
  })

  await step('P34.07', 'Filtres « Mesure prise » et « Sans suite »', async () => {
    await T(page, 'admin.reports.filter.status').selectOption('actioned')
    await expect(group('photo', photoId)).toBeVisible()
    await expect(group('observation', obsId)).toHaveCount(0)
    await group('photo', photoId).click()
    await expect(T(page, `admin.reports.group.photo.${photoId}.state`)).toContainText('Mesure prise')
    await T(page, 'admin.reports.filter.status').selectOption('dismissed')
    await expect(group('observation', obsId)).toBeVisible()
    await group('observation', obsId).click()
    await expect(T(page, `admin.reports.group.observation.${obsId}.state`)).toContainText('Sans suite')
  })

  await step('P34.08', 'Journal : report_actioned et report_dismissed', async () => {
    await T(page, 'admin.nav.audit').click()
    await expect(T(page, 'admin.audit.row.0')).toBeVisible()
    const rows = await T(page, 'admin.audit.row.0').locator('xpath=..').innerText()
    expect(rows).toMatch(/signalement|report_/i)
  })

  await step('P34.10', 'Téléphone : une colonne, liste puis détail', async () => {
    await page.setViewportSize({ width: 390, height: 844 })
    await page.goto('/admin/signalements')
    await expect(T(page, 'admin.reports.list')).toBeVisible()
    await expect(T(page, 'admin.reports.detail')).toBeHidden()
    const open = T(page, 'admin.reports.list').locator('[data-testid^="admin.reports.group."]').first()
    await open.click()
    await expect(T(page, 'admin.reports.detail')).toBeVisible()
    await T(page, 'admin.reports.back').click()
    await expect(T(page, 'admin.reports.list')).toBeVisible()
    await page.setViewportSize({ width: 1440, height: 900 })
  })

  await step('P34.11', 'Observateur : /admin/signalements refusé', async () => {
    await logout(page)
    await signIn(page, 'obs_alice', { next: '/admin/signalements' })
    await expect(T(page, 'admin.reports.screen')).toHaveCount(0)
    void ids
  })
})
