import { test, expect, T, TOTP, PASSWORD, signIn } from './support/mock'
import { download, expectAccountHint, expectOneTimeCodeInput, OTPAUTH, paste, readText } from './support/web'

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
    await expectAccountHint(page, 'account.mfa.username', 'obs_alice')
    await expect(T(page, 'account.mfa.password')).toHaveAttribute('autocomplete', 'current-password')
    await T(page, 'account.mfa.password').fill(PASSWORD)
    await T(page, 'account.mfa.start').click()
    await expect(T(page, 'account.mfa.qr')).toBeVisible()
    const href = (await T(page, 'account.mfa.add_to_manager').getAttribute('href')) ?? ''
    const [, label, secret] = OTPAUTH.exec(href) ?? []
    expect(label, href).toBe('obs_alice')
    await expect(T(page, 'account.mfa.secret')).toHaveText(/^([A-Z2-7]{4} )*[A-Z2-7]{1,4}$/)
    expect((await T(page, 'account.mfa.secret').textContent())!.replace(/\s/g, '')).toBe(secret)
    await page.context().grantPermissions(['clipboard-read', 'clipboard-write'])
    await T(page, 'account.mfa.copy_secret').click()
    await expect.poll(() => page.evaluate(() => navigator.clipboard.readText())).toBe(secret)
    await expectOneTimeCodeInput(page, 'account.mfa.code')
  })

  await step('P43.03', 'Code valide : codes de secours et statut actif', async () => {
    await paste(T(page, 'account.mfa.code'), `${TOTP.slice(0, 3)} ${TOTP.slice(3)}`)
    await expect(T(page, 'auth.recovery_codes.list')).toBeVisible()
    await expect(T(page, 'auth.recovery_codes.list').locator('li')).toHaveCount(10)
    await expect(T(page, 'auth.recovery_codes.download')).toBeVisible()
    await T(page, 'auth.recovery_codes.confirm').check()
    await T(page, 'auth.recovery_codes.continue').click()
    await expect(T(page, 'account.mfa.status')).toContainText('Double authentification active')
  })

  await step('P43.04', 'Déconnexion puis reconnexion avec le code', async () => {
    await logout(page)
    await expect(T(page, 'auth.login.login')).toHaveAttribute('autocomplete', 'username')
    await expect(T(page, 'auth.login.login')).toHaveAttribute('name', 'username')
    await expect(T(page, 'auth.login.login')).toHaveAttribute('id', 'username')
    await expect(T(page, 'auth.login.password')).toHaveAttribute('autocomplete', 'current-password')
    await expect(T(page, 'auth.login.password')).toHaveAttribute('name', 'password')
    await expect(T(page, 'auth.login.submit')).toHaveAttribute('type', 'submit')
    await T(page, 'auth.login.login').fill('obs_alice')
    await T(page, 'auth.login.password').fill(PASSWORD)
    await T(page, 'auth.login.submit').click()
    await expectOneTimeCodeInput(page, 'auth.mfa.code')
    await expectAccountHint(page, 'auth.mfa.username', 'obs_alice')
    await T(page, 'auth.mfa.use_recovery').click()
    await expect(T(page, 'auth.mfa.code')).toHaveAttribute('autocomplete', 'off')
    await expect(T(page, 'auth.mfa.code')).toHaveAttribute('name', 'recovery')
    await T(page, 'auth.mfa.use_recovery').click()
    await T(page, 'auth.mfa.code').fill(TOTP)
    await expect(T(page, 'topbar.account')).toBeVisible()
  })

  await step('P43.05', 'Régénérer les codes de secours, journal de sécurité', async () => {
    await page.goto('/compte/securite')
    await T(page, 'account.recovery.regenerate').click()
    await T(page, 'account.recovery.password').fill(PASSWORD)
    await T(page, 'account.recovery.code').fill(TOTP)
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

  await step('P43.12', 'Changement de mot de passe lisible par les gestionnaires', async () => {
    await page.goto('/compte/securite')
    await expectAccountHint(page, 'account.password.username', 'obs_jetable')
    await expect(T(page, 'account.password.current')).toHaveAttribute('autocomplete', 'current-password')
    for (const id of ['account.password.new', 'account.password.confirm']) {
      await expect(T(page, id)).toHaveAttribute('autocomplete', 'new-password')
      await expect(T(page, id)).toHaveAttribute('passwordrules', 'minlength: 10; maxlength: 128;')
    }
    await expect(T(page, 'account.password.submit')).toHaveAttribute('type', 'submit')
    expect(await T(page, 'account.password.new').evaluate((el) => !!el.closest('form'))).toBe(true)
  })
})
