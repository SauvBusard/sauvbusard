import { test, expect, T, TOTP, PASSWORD, signIn } from './support/mock'
import { download, readText } from './support/web'

async function logout(page: import('@playwright/test').Page) {
  await T(page, 'topbar.account').click()
  await T(page, 'account.logout').click()
  await expect(T(page, 'auth.login.screen')).toBeVisible()
}

test('P43 Compte et corbeille dans le navigateur @web-mock', async ({ page, mock, step }) => {
  const alice = mock.state.users.find((u: { key: string }) => u.key === 'alice')
  const mine = mock.state.observations.filter((o: { author_id: string; deleted_at: string | null }) => o.author_id === alice.id && !o.deleted_at)
  const trashed = mine[0]
  trashed.deleted_at = new Date().toISOString()

  await step('P43.01', 'Nom affiché modifié', async () => {
    await signIn(page, 'obs_alice', { next: '/compte' })
    await T(page, 'account.display_name').fill('Alice Fictive Test')
    await T(page, 'account.save').click()
    await expect.poll(() => alice.display_name).toBe('Alice Fictive Test')
    await T(page, 'topbar.account').click()
    await expect(page.getByText('Alice Fictive Test').first()).toBeVisible()
    await page.keyboard.press('Escape')
  })

  await step('P43.02', 'Activer la double authentification : mot de passe, QR, clé', async () => {
    await page.goto('/compte/securite')
    await T(page, 'account.mfa.enable').click()
    await T(page, 'account.mfa.password').fill(PASSWORD)
    await T(page, 'account.mfa.start').click()
    await expect(T(page, 'account.mfa.qr')).toBeVisible()
    await expect(T(page, 'account.mfa.secret')).not.toBeEmpty()
  })

  await step('P43.03', 'Code valide : codes de secours et statut actif', async () => {
    await T(page, 'account.mfa.code').fill(TOTP)
    await T(page, 'account.mfa.confirm').click()
    await expect(T(page, 'auth.recovery_codes.list')).toBeVisible()
    await expect(T(page, 'auth.recovery_codes.list').locator('li')).toHaveCount(10)
    await expect(T(page, 'auth.recovery_codes.download')).toBeVisible()
    await T(page, 'auth.recovery_codes.confirm').check()
    await T(page, 'auth.recovery_codes.continue').click()
    await expect(T(page, 'account.mfa.status')).toContainText('Double authentification active')
  })

  await step('P43.04', 'Déconnexion puis reconnexion avec le code', async () => {
    await logout(page)
    await signIn(page, 'obs_alice', { code: TOTP })
  })

  await step('P43.05', 'Régénérer les codes de secours, journal de sécurité', async () => {
    await page.goto('/compte/securite')
    await T(page, 'account.recovery.regenerate').click()
    await T(page, 'account.recovery.password').fill(PASSWORD)
    await T(page, 'account.recovery.code').fill(TOTP)
    await T(page, 'account.recovery.submit').click()
    await expect(T(page, 'auth.recovery_codes.list').locator('li')).toHaveCount(10)
    await T(page, 'auth.recovery_codes.confirm').check()
    await T(page, 'auth.recovery_codes.continue').click()
    await expect(T(page, 'account.security_events.row.0')).toBeVisible()
  })

  await step('P43.06', 'Désactiver la double authentification', async () => {
    await T(page, 'account.mfa.disable').click()
    await T(page, 'account.mfa.disable.password').fill(PASSWORD)
    await T(page, 'account.mfa.disable.code').fill(TOTP)
    await T(page, 'account.mfa.disable.confirm').click()
    await expect(T(page, 'account.mfa.status')).toContainText('Double authentification inactive')
  })

  await step('P43.07', 'Corbeille : jours restants, restaurer une observation', async () => {
    await page.goto('/corbeille')
    await expect(T(page, 'trash.screen')).toBeVisible()
    await expect(T(page, `trash.row.${trashed.id}`)).toBeVisible()
    await expect(T(page, `trash.row.${trashed.id}.days_left`)).toContainText(/\d/)
    await T(page, `trash.restore.${trashed.id}`).click()
    await expect(T(page, `trash.row.${trashed.id}`)).toHaveCount(0)
    expect(trashed.deleted_at).toBeNull()
  })

  await step('P43.08', 'Suppression définitive puis vider la corbeille', async () => {
    const [a, b] = mine.slice(1, 3)
    a.deleted_at = b.deleted_at = new Date().toISOString()
    await page.reload()
    await T(page, `trash.purge.${a.id}`).click()
    await T(page, 'confirm.ok').click()
    await expect(T(page, `trash.row.${a.id}`)).toHaveCount(0)
    expect(mock.state.observations.find((o: { id: string }) => o.id === a.id)).toBeUndefined()
    await T(page, 'trash.empty').click()
    await T(page, 'confirm.ok').click()
    await expect(T(page, 'trash.empty_state')).toBeVisible()
  })

  await step('P43.09', 'Export RGPD : JSON de l’utilisatrice seulement', async () => {
    await page.goto('/compte/donnees')
    const file = await download(page, () => T(page, 'account.export').click())
    const json = JSON.parse(readText(file.path))
    expect(json.user.pseudonym).toBe('obs_alice')
    const other = mock.state.observations.find((o: { author_id: string }) => o.author_id !== alice.id)
    expect(JSON.stringify(json)).not.toContain(other.id)
  })

  await step('P43.10', 'Préférences : thème sombre, densité, raccourcis désactivés', async () => {
    await page.goto('/compte/preferences')
    await T(page, 'account.prefs.theme.dark').locator('xpath=..').click()
    await expect(page.locator('html')).toHaveAttribute('data-theme', 'dark')
    await T(page, 'account.prefs.density.comfortable').locator('xpath=..').click()
    await expect(T(page, 'account.prefs.density.comfortable')).toBeChecked()
    await T(page, 'account.prefs.shortcuts').click()
    await expect(T(page, 'account.prefs.shortcuts')).toHaveAttribute('aria-checked', 'false')
    await page.locator('body').click({ position: { x: 5, y: 300 } })
    await page.keyboard.press('g')
    await page.keyboard.press('o')
    await expect(page).toHaveURL(/\/compte\/preferences/)
  })

  await step('P43.11', 'Compte jetable : suppression différée puis annulation', async () => {
    const tmp = { ...alice, id: 'ffffffff-0000-7000-8000-000000000001', key: 'obs_jetable', pseudonym: 'obs_jetable', display_name: null, password: PASSWORD, totp_enabled: false, coordinator_sector_ids: [], blocked: [], endorsements: [], deletion_due_at: null }
    mock.state.users.push(tmp)
    await logout(page)
    await signIn(page, 'obs_jetable', { next: '/compte/donnees' })
    await T(page, 'account.delete').click()
    await T(page, 'account.delete.mode').getByText(/anonymement/i).click()
    await T(page, 'account.delete.password').fill(PASSWORD)
    await T(page, 'account.delete.confirm').click()
    await expect(T(page, 'gate.deletion')).toBeVisible()
    await expect(T(page, 'gate.deletion')).toContainText(/Suppression prévue le/)
    await T(page, 'gate.deletion.cancel').click()
    await expect(T(page, 'gate.deletion')).toHaveCount(0)
    await expect(T(page, 'account.delete')).toBeVisible()
  })
})
