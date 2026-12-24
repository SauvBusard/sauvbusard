import { test, expect, T, TOTP, PASSWORD, signIn, installMock } from './support/mock'
import { expected } from './support/seed'

const totals = expected.summary.y2026.totals as Record<string, number>
const TILES = ['pairs_observed', 'nests_located', 'nests_with_intervention', 'nests_failed', 'nests_success', 'fledged_total'] as const
const DATA_FILES = ['manifest.json', 'departements.geojson', 'sectors.geojson', 'observations.csv', 'nests.csv', 'nest_visits.csv', 'chicks.csv', 'departements.csv', 'species.csv', 'codes.csv']

async function expectTiles(page: import('@playwright/test').Page) {
  await expect(T(page, 'analysis.screen')).toBeVisible({ timeout: 30_000 })
  for (const k of TILES) await expect(T(page, `analysis.tile.${k}`).locator('.value'), k).toHaveText(String(totals[k] ?? 0), { timeout: 30_000 })
}

async function logout(page: import('@playwright/test').Page) {
  await T(page, 'topbar.account').click()
  await T(page, 'account.logout').click()
  await expect(T(page, 'auth.login.screen')).toBeVisible()
}

test('P54 Données réservées aux membres validés @web-mock', async ({ page, context, mock, step }) => {
  test.setTimeout(240_000)
  mock.state.users.find((u: { key: string }) => u.key === 'alice').role = 'data_manager'
  const requested: string[] = []
  page.on('request', (r) => {
    if (/\/(sample-)?snapshot\//.test(new URL(r.url()).pathname)) requested.push(r.url())
  })
  const bearerOf = (u: { id: string }) => new RegExp(`^Bearer t-${u.id}`)

  await step('P54.01', 'Anonyme : aucun chemin vers les données', async () => {
    for (const path of ['/analyse', '/analyse?annee=2025&x=semaine:20-26', '/analyse/reproduction', '/sql', '/donnees', '/donnees/dictionnaire']) {
      await page.goto(path)
      await expect(page).toHaveURL(/\/connexion\?suite=/)
      await expect(T(page, 'auth.login.screen')).toBeVisible()
    }
    await page.goto('/')
    await expect(T(page, 'home.screen')).toBeVisible()
    await page.goto('/regles')
    await page.keyboard.press('Control+k')
    await T(page, 'palette.input').pressSequentially('analyse')
    await expect(T(page, 'palette.dialog')).not.toContainText('Tableau de bord')
    await page.keyboard.press('Escape')
    expect(requested).toEqual([])
    expect(mock.snapshotCalls).toEqual([])
    const anonymous = await page.evaluate(async () => {
      const res = await fetch('/snapshot/manifest.json', { credentials: 'omit' })
      return { status: res.status, body: (await res.json()) as { code?: string } }
    })
    expect(anonymous).toEqual({ status: 401, body: expect.objectContaining({ code: 'unauthorized' }) })
    expect(mock.snapshotCalls.every((c) => c.status === 401)).toBe(true)
    mock.snapshotCalls.length = 0
  })

  await step('P54.02', 'Compte en attente : écran d’attente, aucune donnée', async () => {
    await signIn(page, 'obs_attente')
    for (const path of ['/analyse', '/sql', '/donnees']) {
      await page.goto(path)
      await expect(T(page, 'gate.pending')).toBeVisible()
      await expect(T(page, 'analysis.screen')).toHaveCount(0)
    }
    expect(mock.snapshotCalls).toEqual([])
    await logout(page)
  })

  await step('P54.03', 'Membre validé : requêtes authentifiées, résultats du jeu d’essai', async () => {
    const alice = mock.state.users.find((u: { key: string }) => u.key === 'alice')
    await signIn(page, 'obs_alice', { next: '/analyse' })
    await expectTiles(page)
    const calls = mock.snapshotCalls
    for (const file of DATA_FILES) expect(calls.filter((c: { file: string }) => c.file === file).length, file).toBeGreaterThan(0)
    for (const c of calls) {
      expect(c.authorization, c.file).toMatch(bearerOf(alice))
      expect(c.status, c.file).toBe(200)
    }
    expect(requested.every((u) => !u.includes('sample-snapshot'))).toBe(true)
    await T(page, 'sidebar.item.sql').click()
    await expect(T(page, 'sql.screen')).toBeVisible()
    await T(page, 'sidebar.item.data').click()
    await expect(T(page, 'data.screen')).toBeVisible()
    await expect(T(page, 'data.notice')).toContainText('ne diffusez pas les localisations de nids')
    await expect(page.locator('main, #contenu').first()).not.toContainText(/données ouvertes|ODbL|snapshot public/i)
  })

  await step('P54.04', 'Exports : rappel de réserve à la conservation', async () => {
    await T(page, 'sidebar.item.analysis').click()
    await expectTiles(page)
    await T(page, 'analysis.chart.phenology.export_csv').click()
    await expect(page.getByText('Export réservé au travail de conservation')).toBeVisible()
  })

  await step('P54.05', 'Fichiers téléchargés avec l’identité du membre', async () => {
    await T(page, 'sidebar.item.data').click()
    const before = mock.snapshotCalls.length
    const [download] = await Promise.all([page.waitForEvent('download'), T(page, 'data.download.nests.csv').click()])
    expect(download.suggestedFilename()).toBe('nests.csv')
    const last = mock.snapshotCalls[mock.snapshotCalls.length - 1]
    expect(mock.snapshotCalls.length).toBeGreaterThan(before)
    expect(last).toMatchObject({ file: 'nests.csv', status: 200 })
    expect(last.authorization).toMatch(/^Bearer t-/)
  })

  await step('P54.06', 'Jeton rejeté pendant la session : renouvellement transparent', async () => {
    await page.goto('/compte')
    await expect(T(page, 'topbar.account')).toBeVisible()
    mock.snapshotCalls.length = 0
    mock.expireAccess()
    await T(page, 'sidebar.item.analysis').click()
    await expectTiles(page)
    const statuses = mock.snapshotCalls.map((c: { status: number }) => c.status)
    expect(statuses).toContain(401)
    expect(statuses[statuses.length - 1]).toBe(200)
    const tokens = new Set(mock.snapshotCalls.map((c: { authorization: string }) => c.authorization))
    expect(tokens.size).toBeGreaterThan(1)
  })

  await step('P54.07', 'Déconnexion : plus rien en mémoire, retour arrière sans données', async () => {
    await expect.poll(() => page.workers().length).toBeGreaterThan(0)
    await logout(page)
    await expect.poll(() => page.workers().length).toBe(0)
    await page.goBack()
    await expect(T(page, 'analysis.screen')).toHaveCount(0)
    await expect(T(page, 'auth.login.screen')).toBeVisible()
    await page.goForward()
    await expect(T(page, 'analysis.screen')).toHaveCount(0)
    mock.snapshotCalls.length = 0
    await signIn(page, 'obs_alice', { next: '/analyse' })
    await expectTiles(page)
    expect(mock.snapshotCalls.length).toBeGreaterThan(0)
  })

  await step('P54.08', 'Deuxième onglet : déconnexion propagée', async () => {
    const second = await context.newPage()
    const other = await installMock(second, { state: mock.state, as: 'obs_alice', quiet: true })
    await second.goto('/analyse')
    await expectTiles(second)
    await logout(page)
    await expect(T(second, 'auth.login.screen')).toBeVisible()
    await expect(T(second, 'analysis.screen')).toHaveCount(0)
    await expect.poll(() => second.workers().length).toBe(0)
    expect(other.snapshotCalls.length).toBeGreaterThan(0)
    await second.close()
  })

  await step('P54.09', 'Session morte : reconnexion puis retour sur l’analyse', async () => {
    await signIn(page, 'obs_alice')
    const background = ['/me/trash', '/me/views'].map((path) => page.waitForResponse((r) => new URL(r.url()).pathname.endsWith(`/api/v1${path}`)))
    await page.goto('/compte')
    await expect(T(page, 'topbar.account')).toBeVisible()
    await Promise.all(background)
    await expect.poll(() => mock.calls.filter((c: { status: number }) => c.status === 0).map((c: { path: string }) => c.path)).toEqual([])
    mock.expireAccess()
    mock.setUser(null)
    await T(page, 'sidebar.item.analysis').click()
    await expect(page).toHaveURL(/\/connexion\?suite=%2Fanalyse/)
    await expect(T(page, 'auth.login.screen')).toBeVisible()
    await T(page, 'auth.login.login').fill('obs_alice')
    await T(page, 'auth.login.password').fill(PASSWORD)
    await T(page, 'auth.login.submit').click()
    await expect(page).toHaveURL(/\/analyse/)
    await expectTiles(page)
  })

  await step('P54.10', 'Compte suspendu pendant la session : accès refusé en français', async () => {
    await logout(page)
    await signIn(page, 'obs_alice')
    await page.goto('/compte')
    const alice = mock.state.users.find((u: { key: string }) => u.key === 'alice')
    alice.status = 'suspended'
    await T(page, 'sidebar.item.analysis').click()
    await expect(T(page, 'app.error')).toContainText('qu’aux membres inscrits et validés')
    await expect(T(page, 'app.error.account')).toBeVisible()
    await expect(T(page, 'analysis.screen')).toHaveCount(0)
    alice.status = 'active'
  })

  await step('P54.11', 'Hors ligne : message clair puis reprise', async () => {
    await page.goto('/compte')
    await expect(T(page, 'topbar.account')).toBeVisible()
    await logout(page)
    await signIn(page, 'obs_alice')
    await page.goto('/compte')
    const isSnapshot = (url: URL) => /^\/snapshot\//.test(url.pathname)
    await page.route(isSnapshot, (route) => route.abort('internetdisconnected'))
    await T(page, 'sidebar.item.analysis').click()
    await expect(T(page, 'app.error')).toContainText('Connexion impossible')
    await expect(T(page, 'analysis.screen')).toHaveCount(0)
    await page.unroute(isSnapshot)
    await T(page, 'app.error').getByRole('button', { name: /réessayer/i }).click()
    await expectTiles(page)
  })
})

test('P54 Jetons d’accès @web-mock', async ({ page, context, mock, step }) => {
  await context.grantPermissions(['clipboard-read', 'clipboard-write'])
  let secret = ''
  const alice = () => mock.state.users.find((u: { key: string }) => u.key === 'alice')
  alice().role = 'data_manager'

  await step('P54.20', 'Section vide, état sans jeton', async () => {
    await signIn(page, 'obs_alice', { next: '/compte/securite' })
    await expect(T(page, 'account.tokens')).toContainText('seulement si vous le cochez')
    await expect(T(page, 'account.tokens.empty')).toBeVisible()
    await expect(T(page, 'account.tokens.create')).toBeEnabled()
  })

  await step('P54.21', 'Création : réauthentification obligatoire', async () => {
    await T(page, 'account.tokens.create').click()
    await expect(T(page, 'account.tokens.dialog')).toBeVisible()
    await expect(T(page, 'account.tokens.name')).toBeFocused()
    await expect(T(page, 'account.tokens.submit')).toBeDisabled()
    await T(page, 'account.tokens.name').fill('assistant MCP')
    await T(page, 'account.tokens.expiry').selectOption('365')
    await expect(T(page, 'account.tokens.write')).not.toBeChecked()
    await expect(T(page, 'account.tokens.write_warning')).toHaveCount(0)
    await T(page, 'account.tokens.password').fill('mauvais-mot-de-passe')
    await T(page, 'account.tokens.submit').click()
    await expect(T(page, 'account.tokens.error')).toContainText('incorrect')
    expect(mock.state.tokens ?? []).toHaveLength(0)
  })

  await step('P54.22', 'Création : secret affiché une seule fois, copiable', async () => {
    await T(page, 'account.tokens.password').fill(PASSWORD)
    await T(page, 'account.tokens.submit').click()
    await expect(T(page, 'account.tokens.secret')).toHaveText(/^sbp_[\w-]{20,}$/)
    secret = (await T(page, 'account.tokens.secret').innerText()).trim()
    await expect(T(page, 'account.tokens.dialog')).toContainText('ne sera plus jamais affiché')
    const call = mock.callsTo('POST', '/me/tokens').at(-1)
    expect(call.body).toMatchObject({ name: 'assistant MCP', expires_in_days: 365, scopes: ['read'], password: PASSWORD })
    await T(page, 'account.tokens.copy').click()
    expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(secret)
    await T(page, 'account.tokens.done').click()
    await expect(T(page, 'account.tokens.dialog')).toBeHidden()
    await expect(page.locator('body')).not.toContainText(secret)
  })

  await step('P54.23', 'Liste : nom, dates, dernier usage, secret absent', async () => {
    const row = T(page, 'account.tokens.list').locator('tbody tr')
    await expect(row).toHaveCount(1)
    await expect(row).toContainText('assistant MCP')
    await expect(row).toContainText('Jamais')
    await expect(row).toContainText('Lecture seule')
    const listed = await page.evaluate(async () => (await (await fetch('/api/v1/me/tokens')).json()) as Record<string, unknown>[])
    expect(listed).toHaveLength(1)
    expect(Object.keys(listed[0]!).sort()).toEqual(['created_at', 'expires_at', 'id', 'last_used_at', 'name', 'scopes'])
    expect(listed[0]!.scopes).toEqual(['read'])
    expect(JSON.stringify(listed)).not.toContain(secret)
  })

  await step('P54.24', 'Le jeton ouvre le snapshot, puis cesse après révocation', async () => {
    const fetchWith = (token: string) =>
      page.evaluate(async (t) => (await fetch('/snapshot/manifest.json', { headers: { Authorization: `Bearer ${t}` } })).status, token)
    expect(await fetchWith(secret)).toBe(200)
    await page.reload()
    const id = mock.state.tokens[0].id
    await expect(T(page, 'account.tokens.list').locator('tbody tr')).toContainText(/\d{2}\/\d{2}\/\d{4}/)
    await T(page, `account.tokens.revoke.${id}`).click()
    await expect(T(page, 'account.tokens.confirm.dialog')).toContainText('assistant MCP')
    await T(page, 'account.tokens.confirm.cancel').click()
    await expect(T(page, `account.tokens.revoke.${id}`)).toBeVisible()
    await T(page, `account.tokens.revoke.${id}`).click()
    await T(page, 'account.tokens.confirm.ok').click()
    await expect(T(page, 'account.tokens.empty')).toBeVisible()
    expect(await fetchWith(secret)).toBe(401)
  })

  await step('P54.25', 'Limite de 5 jetons actifs', async () => {
    for (let i = 1; i <= 4; i++) {
      await T(page, 'account.tokens.create').click()
      await T(page, 'account.tokens.name').fill(`script ${i}`)
      await T(page, 'account.tokens.password').fill(PASSWORD)
      await T(page, 'account.tokens.submit').click()
      await expect(T(page, 'account.tokens.secret')).toBeVisible()
      await T(page, 'account.tokens.done').click()
    }
    await expect(T(page, 'account.tokens.list').locator('tbody tr')).toHaveCount(4)
    mock.state.tokens.push({ id: 'tok-ailleurs', user_id: alice().id, name: 'autre onglet', token: 'sbp_autre', created_at: new Date().toISOString(), expires_at: new Date(Date.now() + 86400000).toISOString(), last_used_at: null, revoked: false })
    await T(page, 'account.tokens.create').click()
    await T(page, 'account.tokens.name').fill('trop')
    await T(page, 'account.tokens.password').fill(PASSWORD)
    await T(page, 'account.tokens.submit').click()
    await expect(T(page, 'account.tokens.error')).toContainText('5 jetons actifs')
    await page.keyboard.press('Escape')
    await page.reload()
    await expect(T(page, 'account.tokens.limit')).toBeVisible()
    await expect(T(page, 'account.tokens.create')).toBeDisabled()
  })

  await step('P54.26', 'Clavier : ouverture, focus, fermeture', async () => {
    const id = mock.state.tokens.find((t: { revoked: boolean }) => !t.revoked).id
    await T(page, `account.tokens.revoke.${id}`).click()
    await T(page, 'account.tokens.confirm.ok').click()
    await expect(T(page, 'account.tokens.create')).toBeEnabled()
    await T(page, 'account.tokens.create').focus()
    await page.keyboard.press('Enter')
    await expect(T(page, 'account.tokens.name')).toBeFocused()
    await page.keyboard.press('Escape')
    await expect(T(page, 'account.tokens.dialog')).toBeHidden()
    await expect(T(page, 'account.tokens.create')).toBeFocused()
  })

  await step('P54.27', 'Double authentification : code demandé', async () => {
    await T(page, 'topbar.account').click()
    await T(page, 'account.logout').click()
    await signIn(page, 'admin_dan', { code: TOTP, next: '/compte/securite' })
    await T(page, 'account.tokens.create').click()
    await expect(T(page, 'account.tokens.code')).toBeVisible()
    await T(page, 'account.tokens.name').fill('admin')
    await T(page, 'account.tokens.password').fill(PASSWORD)
    await expect(T(page, 'account.tokens.submit')).toBeDisabled()
    await T(page, 'account.tokens.code').fill('000000')
    await T(page, 'account.tokens.submit').click()
    await expect(T(page, 'account.tokens.error')).toContainText('Code incorrect')
    await T(page, 'account.tokens.code').fill(TOTP)
    await T(page, 'account.tokens.submit').click()
    await expect(T(page, 'account.tokens.secret')).toBeVisible()
    await T(page, 'account.tokens.done').click()
    await expect(T(page, 'account.tokens.list').locator('tbody tr')).toHaveCount(1)
  })

  await step('P54.28', 'Jeton autorisé à modifier : case décochée par défaut, avertissement, portée write', async () => {
    await T(page, 'account.tokens.create').click()
    await T(page, 'account.tokens.name').fill('assistant MCP écriture')
    await expect(T(page, 'account.tokens.write')).not.toBeChecked()
    await T(page, 'account.tokens.write').check()
    await expect(T(page, 'account.tokens.write_warning')).toContainText('créer, modifier et mettre à la corbeille')
    await expect(T(page, 'account.tokens.write_warning')).toContainText('journal de sécurité')
    await T(page, 'account.tokens.password').fill(PASSWORD)
    await T(page, 'account.tokens.code').fill(TOTP)
    await T(page, 'account.tokens.submit').click()
    await expect(T(page, 'account.tokens.secret')).toBeVisible()
    await expect(T(page, 'account.tokens.dialog')).toContainText('permet de modifier vos données')
    expect(mock.callsTo('POST', '/me/tokens').at(-1).body).toMatchObject({ name: 'assistant MCP écriture', scopes: ['read', 'write'] })
    await T(page, 'account.tokens.done').click()
    const created = mock.state.tokens.at(-1)
    await expect(T(page, `account.tokens.scope.${created.id}`)).toHaveText('Modification')
    const other = mock.state.tokens.find((t: { name: string }) => t.name === 'admin')
    await expect(T(page, `account.tokens.scope.${other.id}`)).toHaveText('Lecture seule')
  })
})
