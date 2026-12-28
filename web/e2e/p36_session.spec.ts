import { test, expect } from './support/step'
import { expectAccountHint, expectOneTimeCodeInput, paste, tid } from './support/web'
import { apiUrl, dataset, password } from './support/seed'
import { freshTotp, login, logout, serverLog } from './support/real'
import { cardFile } from './support/card'

const webOrigin = new URL(process.env.QA_WEB_URL ?? 'http://127.0.0.1:18789').origin
const runTag = Date.now().toString(36)

test('P36 Session web, double authentification, états du compte @web', async ({ page, context, step }) => {
  test.setTimeout(180_000)
  const cookies = async () => (await context.cookies()).find((c) => c.name === 'sb_refresh')

  await step('P36.01', 'Mauvais mot de passe : erreur et focus', async () => {
    await login(page, 'obs_alice', { pass: 'mauvais-mdp-123' })
    await expect(tid(page, 'auth.error')).toContainText('Pseudonyme ou mot de passe incorrect')
    await expect(tid(page, 'auth.login.password')).toBeFocused()
  })

  await step('P36.02', 'Administrateur : code faux puis juste, collé avec une espace et envoyé seul', async () => {
    await login(page, 'admin_dan')
    await expect(tid(page, 'auth.mfa.screen')).toBeVisible()
    await expectOneTimeCodeInput(page, 'auth.mfa.code')
    await expectAccountHint(page, 'auth.mfa.username', 'admin_dan')
    await tid(page, 'auth.mfa.code').fill('000000')
    await expect(tid(page, 'auth.error')).toContainText('Code incorrect')
    const code = await freshTotp()
    await paste(tid(page, 'auth.mfa.code'), `${code.slice(0, 3)} ${code.slice(3)}`)
    await expect(page).toHaveURL(/\/carte/)
    await expect(tid(page, 'sidebar.group.admin')).toBeVisible()
  })

  await step('P36.03', 'Cookie sb_refresh durci, aucun jeton dans le stockage', async () => {
    const c = await cookies()
    expect(c, 'cookie sb_refresh').toBeTruthy()
    expect(c!.httpOnly).toBe(true)
    expect(c!.secure).toBe(true)
    expect(c!.sameSite).toBe('Strict')
    expect(c!.path).toBe('/api/v1/auth')
    const storage = await page.evaluate(() => ({ local: { ...localStorage }, session: { ...sessionStorage } }))
    const all = JSON.stringify(storage)
    expect(all).not.toMatch(/eyJ[A-Za-z0-9_-]{10,}/)
    expect(Object.keys(storage.local).filter((k) => k.startsWith('sb.u.') && /\d{1,2}\.\d{3,}/.test(storage.local[k]))).toEqual([])
  })

  await step('P36.04', 'Rechargement : toujours connecté, même vue', async () => {
    const url = page.url()
    await page.reload()
    await expect(tid(page, 'topbar.account')).toBeVisible()
    expect(page.url()).toBe(url)
  })

  await step('P36.04b', 'Rechargement pendant un rafraîchissement : toujours connecté', async () => {
    const refreshUrl = '**/api/v1/auth/refresh'
    const held = new Promise<void>((resolve) => {
      void page.route(refreshUrl, async (route) => {
        const cookie = await cookies()
        const rotated = await fetch(`${apiUrl}/api/v1/auth/refresh`, {
          method: 'POST',
          headers: { cookie: `sb_refresh=${cookie!.value}`, origin: webOrigin, 'x-requested-with': 'sauvbusard' },
        })
        expect(rotated.status).toBe(200)
        await route.abort('failed')
        resolve()
      })
    })
    await held
    await page.unroute(refreshUrl)
    await page.reload()
    await expect(tid(page, 'topbar.account')).toBeVisible()
    expect(serverLog()).not.toContain('refresh_reused')
  })

  await step('P36.05', 'Deux onglets pendant plus de 30 s : aucune réutilisation de jeton', async () => {
    const other = await context.newPage()
    await other.goto('/nids')
    await expect(tid(other, 'ws.table')).toBeVisible()
    const deadline = Date.now() + 32_000
    let i = 0
    while (Date.now() < deadline) {
      const p = i++ % 2 === 0 ? page : other
      await p.evaluate(() => fetch('/api/v1/me', { credentials: 'include' }).catch(() => null))
      await p.getByTestId('topbar.search').click()
      await p.keyboard.press('Escape')
    }
    await expect(tid(page, 'topbar.account')).toBeVisible()
    await expect(tid(other, 'topbar.account')).toBeVisible()
    expect(serverLog()).not.toContain('refresh_reused')
    await other.close()
  })

  await step('P36.06', 'Déconnexion d’un onglet : l’autre revient à la connexion', async () => {
    const other = await context.newPage()
    await other.goto('/nids')
    await expect(tid(other, 'topbar.account')).toBeVisible()
    await logout(page)
    await expect(tid(other, 'auth.login.screen')).toBeVisible({ timeout: 2_000 })
    await other.close()
  })

  await step('P36.07', 'Refresh : ancien cookie, absence de en-tête, origine inconnue', async () => {
    await login(page, 'obs_alice')
    await expect(tid(page, 'topbar.account')).toBeVisible()
    const cookie = await cookies()
    const header = `sb_refresh=${cookie!.value}`
    const base = { method: 'POST', headers: { cookie: header, origin: webOrigin } }
    const noHeader = await fetch(`${apiUrl}/api/v1/auth/refresh`, base)
    expect([400, 401, 403]).toContain(noHeader.status)
    const badOrigin = await fetch(`${apiUrl}/api/v1/auth/refresh`, { method: 'POST', headers: { cookie: header, origin: 'https://exemple.test', 'x-requested-with': 'sauvbusard' } })
    expect([400, 401, 403]).toContain(badOrigin.status)
    const ok = await fetch(`${apiUrl}/api/v1/auth/refresh`, { method: 'POST', headers: { ...base.headers, 'x-requested-with': 'sauvbusard' } })
    expect(ok.status).toBe(200)
    const replayRefresh = () => fetch(`${apiUrl}/api/v1/auth/refresh`, { method: 'POST', headers: { ...base.headers, 'x-requested-with': 'sauvbusard' } })
    expect((await replayRefresh()).status).toBe(200)
    await expect.poll(async () => (await replayRefresh()).status, { timeout: 20_000, intervals: [500] }).toBe(401)
    await context.clearCookies()
  })

  await step('P36.08', 'Politique de confidentialité à accepter', async () => {
    await login(page, 'obs_ancien')
    await expect(tid(page, 'gate.consent')).toBeVisible()
    await expect(tid(page, 'sidebar')).toHaveCount(0)
    await tid(page, 'gate.consent.accept').click()
    await expect(page).toHaveURL(/\/carte/)
    await expect(tid(page, 'ws.map')).toBeVisible()
    await logout(page)
  })

  await step('P36.09', 'Nouvelles règles à accepter', async () => {
    await login(page, 'obs_regles')
    await expect(tid(page, 'gate.terms')).toBeVisible()
    await tid(page, 'gate.terms.accept').click()
    await expect(page).toHaveURL(/\/carte/)
    await logout(page)
  })

  await step('P36.10', 'Compte suspendu', async () => {
    await login(page, 'obs_suspendu')
    await expect(tid(page, 'auth.error')).toContainText('Compte suspendu')
  })

  await step('P36.10b', 'Compte refusé : connexion, motif et renvoi proposé', async () => {
    await login(page, 'obs_refuse')
    await expect(tid(page, 'gate.rejected')).toBeVisible()
    await expect(tid(page, 'gate.rejected')).toContainText('Demande refusée')
    await expect(tid(page, 'gate.rejected.reason')).toHaveText('Compte de test refusé')
    await expect(tid(page, 'gate.rejected.resubmit')).toBeVisible()
    await expect(tid(page, 'sidebar.group.field')).toHaveCount(0)
    await tid(page, 'gate.logout').click()
    await expect(tid(page, 'auth.login.screen')).toBeVisible()
  })

  const pseudo = `qa_web_${runTag}`
  await step('P36.11', 'Inscription : mot de passe court, consentements', async () => {
    await page.goto('/connexion')
    await tid(page, 'auth.login.to_register').click()
    await expect(tid(page, 'auth.register.pseudonym')).toHaveAttribute('autocomplete', 'username')
    await expect(tid(page, 'auth.register.password')).toHaveAttribute('autocomplete', 'new-password')
    await expect(tid(page, 'auth.register.password')).toHaveAttribute('passwordrules', 'minlength: 10; maxlength: 128;')
    await expect(tid(page, 'auth.register.identity')).toContainText('Visibles des seuls administrateurs')
    await expect(tid(page, 'auth.register.first_name')).toHaveAttribute('autocomplete', 'given-name')
    await expect(tid(page, 'auth.register.last_name')).toHaveAttribute('autocomplete', 'family-name')
    await expect(tid(page, 'auth.register.email')).toHaveAttribute('autocomplete', 'email')
    await tid(page, 'auth.register.first_name').fill('Camille')
    await tid(page, 'auth.register.last_name').fill('Fictive')
    await tid(page, 'auth.register.email').fill('camille.fictive')
    await tid(page, 'auth.register.email').blur()
    await expect(page.getByText('Adresse e-mail invalide.', { exact: true })).toBeVisible()
    await tid(page, 'auth.register.email').fill(`camille.${runTag}@example.test`)
    await expect(page.getByText('Adresse e-mail invalide.', { exact: true })).toHaveCount(0)
    await expect(tid(page, 'auth.register.pseudonym.help')).toContainText('3 à 32 caractères, sans espace ni accent')
    await expect(tid(page, 'auth.register.password.help')).toContainText('10 caractères minimum')
    await tid(page, 'auth.register.pseudonym').fill('qaé')
    await expect(tid(page, 'auth.register.pseudonym.error')).toContainText('« é » n’est pas autorisé : lettres sans accent')
    await tid(page, 'auth.register.pseudonym').fill('qa b')
    await expect(tid(page, 'auth.register.pseudonym.error')).toContainText('« espace » n’est pas autorisé')
    await tid(page, 'auth.register.pseudonym').fill('qa')
    await expect(tid(page, 'auth.register.pseudonym.error')).toHaveCount(0)
    await tid(page, 'auth.register.pseudonym').blur()
    await expect(tid(page, 'auth.register.pseudonym.error')).toHaveText('Encore 1 caractère (3 minimum)')
    await tid(page, 'auth.register.pseudonym').fill(pseudo)
    await expect(tid(page, 'auth.register.pseudonym.error')).toHaveCount(0)
    await tid(page, 'auth.register.password').fill('court')
    await expect(tid(page, 'auth.register.password.help')).toHaveText('Encore 5 caractères')
    await expect(tid(page, 'auth.register.password.error')).toHaveCount(0)
    await tid(page, 'auth.register.note').fill('Bénévole fictif')
    await expect(tid(page, 'auth.register.password.error')).toHaveText('Encore 5 caractères')
    await expect(tid(page, 'auth.register.password.help')).toHaveCount(0)
    await tid(page, 'auth.register.password').fill('Busard-QA-2026!')
    await expect(tid(page, 'auth.register.password.error')).toHaveCount(0)
    await expect(tid(page, 'auth.register.password.help')).toHaveText('Longueur suffisante')
    await tid(page, 'auth.register.consent').check()
    await expect(tid(page, 'auth.register.submit')).toBeDisabled()
    await tid(page, 'auth.register.card.input').setInputFiles(cardFile('membership_card.jpg'))
    await expect(tid(page, 'auth.register.card.preview')).toBeVisible()
    await expect(tid(page, 'auth.register.submit')).toBeDisabled()
  })

  await step('P36.12', 'Inscription : codes de secours puis attente', async () => {
    await tid(page, 'auth.register.rules').check()
    await tid(page, 'auth.register.submit').click()
    await expect(tid(page, 'auth.recovery_codes.list').locator('li')).toHaveCount(10)
    const first = (await tid(page, 'auth.recovery_codes.list').locator('li').first().innerText()).trim()
    expect(first).toMatch(/[a-z2-7]{4}-[a-z2-7]{4}-[a-z2-7]{4}$/)
    await expect(tid(page, 'auth.recovery_codes.card_status')).toHaveText('Carte d’adhérent envoyée.')
    await expect(tid(page, 'auth.recovery_codes.continue')).toBeDisabled()
    await tid(page, 'auth.recovery_codes.confirm').check()
    await tid(page, 'auth.recovery_codes.continue').click()
    await expect(tid(page, 'gate.pending')).toBeVisible()
    await expect(tid(page, 'gate.pending.card.status')).toContainText('Carte d’adhérent envoyée le')
    await expect(tid(page, 'sidebar.group.field')).toHaveCount(0)
    await expect(tid(page, 'topbar.account')).toBeVisible()
  })

  const api = `${apiUrl}/api/v1`
  const adminToken = async (): Promise<string> => {
    const first = await (await fetch(`${api}/auth/login`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ login: 'admin_dan', password }) })).json()
    const done = await fetch(`${api}/auth/login/mfa`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ mfa_token: first.mfa_token, code: await freshTotp() }) })
    return (await done.json()).access_token
  }
  const adminFind = async (token: string) =>
    (await (await fetch(`${api}/admin/users?q=${pseudo}`, { headers: { authorization: `Bearer ${token}` } })).json()).items.find((u: { pseudonym: string }) => u.pseudonym === pseudo)

  await step('P36.12b', 'Refus avec motif, puis demande corrigée et renvoyée', async () => {
    const token = await adminToken()
    const registered = await adminFind(token)
    expect(registered.first_name).toBe('Camille')
    expect(registered.email).toBe(`camille.${runTag}@example.test`)
    const empty = await fetch(`${api}/admin/users/${registered.id}/status`, { method: 'PUT', headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' }, body: JSON.stringify({ status: 'rejected', reason: '  ' }) })
    expect(empty.status).toBe(422)
    const refused = await fetch(`${api}/admin/users/${registered.id}/status`, { method: 'PUT', headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' }, body: JSON.stringify({ status: 'rejected', reason: 'Nom illisible sur la carte' }) })
    expect(refused.status).toBe(200)
    await page.reload()
    await expect(tid(page, 'gate.rejected.reason')).toHaveText('Nom illisible sur la carte')
    await tid(page, 'gate.rejected.resubmit').click()
    await expect(tid(page, 'auth.resubmit.screen')).toBeVisible()
    await expect(tid(page, 'auth.resubmit.first_name')).toHaveValue('Camille')
    await expect(tid(page, 'auth.resubmit.pseudonym')).toHaveValue(pseudo)
    await tid(page, 'auth.resubmit.last_name').fill('Fictive-Exemple')
    await tid(page, 'auth.resubmit.email').fill('')
    await tid(page, 'auth.resubmit.submit').click()
    await expect(page.getByText('Adresse e-mail invalide.', { exact: true })).toBeVisible()
    await tid(page, 'auth.resubmit.email').fill(`camille.exemple.${runTag}@example.test`)
    await tid(page, 'auth.resubmit.note').fill('Nouvelle carte lisible')
    await tid(page, 'auth.resubmit.submit').click()
    await expect(tid(page, 'gate.pending')).toBeVisible()
    await expect(tid(page, 'gate.pending.resubmitted')).toHaveText('Demande renvoyée. Un administrateur va l’examiner.')
    const again = await adminFind(token)
    expect(again.status).toBe('pending')
    expect(again.last_name).toBe('Fictive-Exemple')
    expect(again.resubmitted_at).toBeTruthy()
    expect(again.status_reason).toBeNull()
  })

  await step('P36.13', 'Mot de passe oublié avec un code de secours', async () => {
    await logout(page)
    await tid(page, 'auth.login.forgot').click()
    await expect(tid(page, 'auth.recover.login')).toHaveAttribute('autocomplete', 'username')
    await expect(tid(page, 'auth.recover.code')).toHaveAttribute('autocomplete', 'off')
    await expect(tid(page, 'auth.recover.new_password')).toHaveAttribute('autocomplete', 'new-password')
    await expect(tid(page, 'auth.recover.new_password')).toHaveAttribute('passwordrules', 'minlength: 10; maxlength: 128;')
    await tid(page, 'auth.recover.login').fill('obs_bruno')
    const code = (dataset.users.find((u: { pseudonym: string }) => u.pseudonym === 'obs_bruno').recovery_codes as string[])[0]
    await tid(page, 'auth.recover.code').fill(code)
    await tid(page, 'auth.recover.new_password').fill('Nouveau-Busard-2026!')
    await tid(page, 'auth.recover.submit').click()
    await expect(page).toHaveURL(/\/carte/)
    await expect(tid(page, 'ws.map')).toBeVisible()
    await logout(page)
  })

  await step('P36.14', 'Sans « Rester connecté » : cookie de 24 h', async () => {
    await login(page, 'obs_alice')
    await expect(tid(page, 'topbar.account')).toBeVisible()
    const c = (await cookies())!
    const days = (c.expires - Date.now() / 1000) / 86400
    expect(days).toBeGreaterThan(0.9)
    expect(days).toBeLessThan(1.1)
    await logout(page)
  })

  await step('P36.15', '« Rester connecté » : cookie de 30 jours repoussé', async () => {
    await login(page, 'obs_alice', { remember: true })
    await expect(tid(page, 'topbar.account')).toBeVisible()
    const before = (await cookies())!
    expect((before.expires - Date.now() / 1000) / 86400).toBeGreaterThan(29)
    await expect
      .poll(
        async () => {
          await page.reload()
          await expect(tid(page, 'topbar.account')).toBeVisible()
          return (await cookies())!.expires
        },
        { timeout: 30_000 }
      )
      .toBeGreaterThan(before.expires)
    await logout(page)
  })

  await step('P36.16', 'Actualiser les données : administrateur seulement', async () => {
    await login(page, 'admin_dan', { code: await freshTotp() })
    await expect(tid(page, 'topbar.account')).toBeVisible()
    await tid(page, 'topbar.search').click()
    await tid(page, 'palette.input').fill('actualiser')
    await tid(page, 'palette.action.refresh_snapshot').click()
    await expect(tid(page, 'toast').filter({ hasText: 'Actualisation des données lancée.' })).toBeVisible()
    await logout(page)
    await login(page, 'obs_alice')
    await tid(page, 'topbar.search').click()
    await tid(page, 'palette.input').fill('actualiser')
    await expect(tid(page, 'palette.action.refresh_snapshot')).toHaveCount(0)
  })

  const memberToken = async (): Promise<string> => (await (await fetch(`${api}/auth/login`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ login: 'obs_extra_1', password }) })).json()).access_token
  const foreign = crypto.randomUUID()
  const stamp = new Date(Date.now() - 60_000).toISOString()
  const created = await fetch(`${api}/observations`, {
    method: 'POST',
    headers: { authorization: `Bearer ${await memberToken()}`, 'content-type': 'application/json' },
    body: JSON.stringify({ id: foreign, created_at: stamp, updated_at: stamp, observed_at: stamp, lat: 48.69012, lon: 6.18234, location_source: 'gps', species: 'cyaneus', sex: 'male', breeding_index: 0, tag_status: 'undefined', melanistic: false, count: 1, notes: '' }),
  })
  expect(created.status).toBe(201)
  const memberSees = async () => (await fetch(`${api}/observations/${foreign}`, { headers: { authorization: `Bearer ${await memberToken()}` } })).status

  await step('P36.17', 'Admin sans 2FA : corbeille d’autrui expliquée avant le clic', async () => {
    await page.keyboard.press('Escape')
    await expect(tid(page, 'palette.dialog')).toBeHidden()
    await logout(page)
    await login(page, 'admin_sans2fa')
    await expect(tid(page, 'topbar.account')).toBeVisible()
    await page.goto('/observations')
    await tid(page, `grid.check.${foreign}`).check()
    await expect(tid(page, `grid.cell.${foreign}.breeding_index`)).toHaveText('Hors période de nidification · 0')
    await expect(tid(page, 'ws.actions.trash')).toBeDisabled()
    await tid(page, 'ws.actions.trash').hover({ force: true })
    await expect(page.getByRole('tooltip').filter({ hasText: 'Double authentification requise' })).toBeVisible()
    await expect(tid(page, 'ws.actions.enable_mfa')).toHaveAttribute('href', '/compte/securite')
    await page.goto(`/observations/${foreign}`)
    await tid(page, 'panel.more').click()
    await expect(tid(page, 'panel.trash')).toHaveCount(0)
    await expect(tid(page, 'panel.trash_mfa')).toBeVisible()
    await page.keyboard.press('Escape')
    expect(await memberSees()).toBe(200)
  })

  await step('P36.18', 'Admin avec 2FA : modifie l’observation d’un autre membre', async () => {
    await logout(page)
    await login(page, 'admin_dan', { code: await freshTotp() })
    await expect(tid(page, 'topbar.account')).toBeVisible()
    await page.goto('/observations')
    await tid(page, `grid.cell.${foreign}.count`).dblclick()
    await tid(page, 'grid.editor').fill('5')
    const saved = page.waitForResponse((r) => r.request().method() === 'POST' && r.url().endsWith('/batch') && (r.request().postData() ?? '').includes(foreign))
    await tid(page, 'grid.editor').press('Enter')
    expect((await saved).status()).toBe(200)
    await expect(tid(page, `grid.cell.${foreign}.count`)).toHaveText('5')
    await expect(page.getByText('Modification non autorisée.')).toHaveCount(0)
    const record = await (await fetch(`${api}/observations/${foreign}`, { headers: { authorization: `Bearer ${await memberToken()}` } })).json()
    expect(record.count).toBe(5)
    expect(record.author_pseudonym).toBe('obs_extra_1')
  })

  await step('P36.19', 'Admin avec 2FA : met à la corbeille l’observation d’un autre membre', async () => {
    await tid(page, `grid.check.${foreign}`).check()
    await expect(tid(page, 'ws.actions.enable_mfa')).toHaveCount(0)
    await tid(page, 'ws.actions.trash').click()
    await tid(page, 'confirm.ok').click()
    await expect(tid(page, `grid.row.${foreign}`)).toHaveCount(0)
    await expect(tid(page, 'toast').filter({ hasText: '1 observation mise à la corbeille' })).toBeVisible()
    await expect(page.getByText('Modification non autorisée.')).toHaveCount(0)
    expect(await memberSees()).toBe(404)
    await page.goto('/admin/corbeille')
    await tid(page, `admin.trash.purge.observation.${foreign}`).click()
    await tid(page, 'admin.confirm.typed').fill('PURGER')
    await tid(page, 'admin.confirm').click()
    await expect(tid(page, `admin.trash.row.observation.${foreign}`)).toHaveCount(0)
  })
})
