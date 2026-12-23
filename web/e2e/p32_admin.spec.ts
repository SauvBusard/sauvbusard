import type { Page } from '@playwright/test'
import { test, expect, T, TOTP, PASSWORD, signIn } from './support/mock'
import { download, readText } from './support/web'

const userOf = (mock: { state: { users: { key: string; id: string; pseudonym: string }[] } }, key: string) => mock.state.users.find((u) => u.key === key)!

async function logout(page: Page) {
  await T(page, 'topbar.account').click()
  await T(page, 'account.logout').click()
  await expect(T(page, 'auth.login.screen')).toBeVisible()
}

test('P32 Administration @web-mock', async ({ page, mock, step }) => {
  const batches = () => mock.callsTo('POST', '/batch')

  await step('P32.01', 'Sans session puis observateur', async () => {
    await page.goto('/admin')
    await expect(page).toHaveURL(/\/connexion\?suite=%2Fadmin/)
    await signIn(page, 'obs_alice')
    await page.goto('/admin')
    await expect(T(page, 'admin.forbidden')).toBeVisible()
    await expect(T(page, 'admin.forbidden')).toContainText('Accès réservé aux administrateurs')
    await expect(T(page, 'sidebar.group.admin')).toHaveCount(0)
  })

  await step('P32.02', 'Connexion admin_dan avec TOTP', async () => {
    await logout(page)
    await signIn(page, 'admin_dan', { code: TOTP })
    await page.goto('/admin')
    await expect(T(page, 'admin.summary.pending')).toContainText(/\d+/)
    const pending = (await T(page, 'admin.summary.pending').innerText()).match(/\d+/)![0]
    expect(Number(pending)).toBeGreaterThanOrEqual(3)
    await expect(T(page, 'admin.summary.storage')).toBeVisible()
    await expect(T(page, 'admin.summary.health')).toBeVisible()
    await expect(T(page, 'sidebar.count.approvals')).toBeVisible()
  })

  const target = userOf(mock, 'attente2')
  await step('P32.03', 'Validation au clavier', async () => {
    await T(page, 'admin.nav.approvals').click()
    const row = T(page, `admin.approvals.row.${target.id}`)
    await expect(row).toBeVisible()
    await expect(row).toContainText('Ornithologue amateur')
    await page.locator('[data-testid^="admin.approvals.row."]').first().focus()
    const isActive = () => row.evaluate((e) => e.hasAttribute('data-active') || e === document.activeElement || e.contains(document.activeElement))
    for (let i = 0; i < 10 && !(await isActive()); i++) await page.keyboard.press('j')
    expect(await isActive()).toBe(true)
    await page.keyboard.press('a')
    await expect(row).toHaveCount(0)
    expect(target && mock.state.users.find((u: { id: string }) => u.id === target.id).status).toBe('active')
    await expect(page.locator('[data-testid^="admin.approvals.row."]:focus, [data-testid^="admin.approvals.row."][data-active]').first()).toBeVisible()
  })

  const refused = userOf(mock, 'attente')
  await step('P32.04', 'Refus avec motif', async () => {
    const row = T(page, `admin.approvals.row.${refused.id}`)
    await row.focus()
    await page.keyboard.press('r')
    await T(page, 'admin.approvals.reason').fill('Doublon')
    await T(page, 'admin.confirm').click()
    await expect(row).toHaveCount(0)
    const u = mock.state.users.find((x: { id: string }) => x.id === refused.id)
    expect(u.status).toBe('rejected')
    expect(u.status_reason).toBe('Doublon')
  })

  const bruno = userOf(mock, 'bruno')
  await step('P32.05', 'Suspendre puis réactiver Bruno', async () => {
    await T(page, 'admin.nav.users').click()
    await T(page, 'admin.users.search').fill('obs_bruno')
    await T(page, `admin.users.row.${bruno.id}`).click()
    await expect(T(page, 'admin.user.panel')).toBeVisible()
    await T(page, 'admin.user.suspend').click()
    await T(page, 'admin.user.reason').fill('Test de suspension')
    await T(page, 'admin.confirm').click()
    await expect(T(page, 'admin.user.status')).toContainText('Suspendu')
    expect(mock.state.users.find((u: { id: string }) => u.id === bruno.id).status).toBe('suspended')
    await T(page, 'admin.user.reactivate').click()
    await expect(T(page, 'admin.user.status')).toContainText('Actif')
    expect(mock.state.users.find((u: { id: string }) => u.id === bruno.id).status).toBe('active')
  })

  await step('P32.06', 'Code de réinitialisation', async () => {
    await T(page, 'admin.user.reset_code').click()
    await expect(T(page, 'admin.user.reset_code.value')).toHaveText(/^[A-Z0-9]{5}-[A-Z0-9]{5}$/)
    const code = await T(page, 'admin.user.reset_code.value').innerText()
    await page.keyboard.press('Escape')
    await expect(T(page, 'admin.user.reset_code.value')).toBeHidden()
    expect(page.url()).not.toContain(code)
    expect(await page.evaluate(() => JSON.stringify([localStorage, sessionStorage, history.state]))).not.toContain(code)
    await expect.poll(() => page.content()).not.toContain(code)
  })

  await step('P32.07', 'Comptes inactifs en attente depuis plus de 14 jours', async () => {
    const stale = userOf(mock, 'attente_vieux')
    await T(page, 'admin.nav.dead').click()
    await T(page, 'admin.dead.filter.pending_stale').click()
    await expect(T(page, `admin.dead.row.${stale.id}`)).toBeVisible()
    await T(page, 'admin.dead.select_all').click()
    await T(page, 'admin.dead.bulk_delete').click()
    const count = (await T(page, 'admin.confirm.dialog').locator('h2').innerText()).match(/\d+/)![0]
    await T(page, 'admin.confirm.typed').fill(`effacer ${count}`)
    await T(page, 'admin.confirm').click()
    await expect(T(page, `admin.dead.row.${stale.id}`)).toHaveCount(0)
  })

  await step('P32.08', 'Stockage', async () => {
    await T(page, 'admin.nav.storage').click()
    await expect(T(page, 'admin.storage.total')).toBeVisible()
    await expect(T(page, 'admin.storage.cap')).toContainText('20')
    await expect(T(page, `admin.storage.user.${bruno.id}`)).toBeVisible()
  })

  await step('P32.09', 'État du serveur', async () => {
    await T(page, 'admin.nav.health').click()
    await expect(T(page, 'admin.health.version')).toBeVisible()
    await expect(T(page, 'admin.health.database')).toBeVisible()
    await expect(T(page, 'admin.health.store')).toBeVisible()
    await expect(T(page, 'admin.health.backup')).toBeVisible()
  })

  await step('P32.10', 'Corbeille : restaurer, supprimer, lot', async () => {
    await T(page, 'admin.nav.trash').click()
    const rows = page.locator('[data-testid^="admin.trash.row."]')
    await expect(rows.first()).toBeVisible()
    const total = await rows.count()
    expect(total).toBeGreaterThanOrEqual(4)
    const testidOf = async (i: number) => (await rows.nth(i).getAttribute('data-testid'))!.replace('admin.trash.row.', '')
    const first = await testidOf(0)
    await T(page, `admin.trash.restore.${first}`).click()
    await expect(T(page, `admin.trash.row.${first}`)).toHaveCount(0)
    const second = await testidOf(0)
    await T(page, `admin.trash.purge.${second}`).click()
    await T(page, 'admin.confirm.typed').fill('PURGER')
    await T(page, 'admin.confirm').click()
    await expect(T(page, `admin.trash.row.${second}`)).toHaveCount(0)
    const a = await testidOf(0)
    const b = await testidOf(1)
    const before = batches().length
    await T(page, `admin.trash.select.${a}`).check()
    await T(page, `admin.trash.select.${b}`).check()
    await T(page, 'admin.trash.bulk_restore').click()
    await expect(T(page, `admin.trash.row.${a}`)).toHaveCount(0)
    await expect(T(page, `admin.trash.row.${b}`)).toHaveCount(0)
    expect(batches().length).toBe(before + 1)
  })

  await step('P32.11', 'Journal des actions', async () => {
    await T(page, 'admin.nav.audit').click()
    await expect(T(page, 'admin.audit.tab.events')).toBeVisible()
    await expect(T(page, 'admin.audit.row.0')).toContainText('admin_dan')
    await expect(T(page, 'admin.audit.row.0')).toContainText(/estaur/)
    await T(page, 'admin.audit.row.0').click()
    await expect(T(page, 'admin.audit.detail')).toBeVisible()
    await page.keyboard.press('Escape')
    const file = await download(page, () => T(page, 'admin.audit.export_csv').click())
    expect(file.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.csv$/)
    expect(readText(file.path).split(/\r?\n/).length).toBeGreaterThan(2)
  })

  await step('P32.12', 'Rechargement : toujours connecté', async () => {
    await page.goto('/admin')
    await expect(T(page, 'admin.summary.pending')).toBeVisible()
  })

  await step('P32.13', 'Déconnexion', async () => {
    await logout(page)
    expect(mock.user).toBeNull()
  })

  await step('P32.14', 'Ancienne adresse /admin/approvals', async () => {
    await signIn(page, 'admin_dan', { code: TOTP })
    await page.goto('/admin/approvals')
    await expect(page).toHaveURL(/\/admin\/validations/)
    expect(PASSWORD).toBeTruthy()
  })
})
