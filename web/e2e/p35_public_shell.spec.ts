import { test, expect, T, PASSWORD, signIn } from './support/mock'

test('P35 Accueil public, navigation, palette @web-mock', async ({ page, mock, step }) => {
  const jsRequests: string[] = []
  page.on('request', (r) => {
    if (r.resourceType() === 'script') jsRequests.push(r.url())
  })

  await step('P35.01', 'Accueil anonyme : aucune donnée', async () => {
    await page.goto('/')
    await expect(T(page, 'home.screen')).toBeVisible()
    await expect(T(page, 'sidebar')).toHaveCount(0)
    await expect(T(page, 'home.members')).toContainText('réservé aux membres')
    await expect(T(page, 'home.register')).toBeVisible()
    await expect(T(page, 'home.map')).toHaveCount(0)
    await expect(T(page, 'home.tile.observations')).toHaveCount(0)
    await expect(T(page, 'home.snapshot_date')).toHaveCount(0)
    await expect(T(page, 'legal.footer.contact')).toBeVisible()
    await expect(page.locator('body')).not.toContainText(/données ouvertes|open data/i)
    expect(mock.snapshotCalls).toEqual([])
  })

  await step('P35.02', 'Pages publiques : règles, sans données', async () => {
    await page.getByRole('navigation', { name: 'Navigation principale' }).getByRole('link', { name: 'Règles' }).click()
    await expect(page).toHaveURL(/\/regles/)
    await expect(T(page, 'sidebar')).toBeVisible()
    await expect(T(page, 'sidebar.group.analysis')).toHaveCount(0)
    await expect(T(page, 'sidebar.item.rules')).toBeVisible()
    await expect(T(page, 'sidebar.login')).toBeVisible()
    await expect(T(page, 'sidebar.group.field')).toHaveCount(0)
  })

  await step('P35.03', 'Palette : l’atelier SQL n’est pas proposé', async () => {
    await page.keyboard.press('Control+k')
    await expect(T(page, 'palette.dialog')).toBeVisible()
    await T(page, 'palette.input').pressSequentially('sql')
    await expect(T(page, 'palette.dialog')).not.toContainText('Atelier SQL')
    await expect(T(page, 'palette.dialog')).not.toContainText('Tableau de bord')
    await page.keyboard.press('Escape')
    await expect(T(page, 'palette.dialog')).toBeHidden()
  })

  await step('P35.03b', 'Focus après navigation par la palette', async () => {
    await page.goto('/a-propos')
    await page.keyboard.press('Control+k')
    await T(page, 'palette.input').pressSequentially('règles')
    await expect(T(page, 'palette.item.0')).toContainText('Règles')
    await page.keyboard.press('Enter')
    await expect(page).toHaveURL(/\/regles/)
    await expect(page.locator('h1')).toBeFocused({ timeout: 1000 })
  })

  await step('P35.04', 'g puis d : sans effet hors session', async () => {
    await page.locator('body').click({ position: { x: 700, y: 5 } })
    await page.keyboard.press('g')
    await page.keyboard.press('d')
    await expect(page).toHaveURL(/\/regles/)
    await expect(T(page, 'data.screen')).toHaveCount(0)
    expect(mock.snapshotCalls).toEqual([])
  })

  await step('P35.05', 'Règles', async () => {
    await T(page, 'sidebar.item.rules').click()
    await expect(T(page, 'legal.rules.list').locator('li')).toHaveCount(5)
    await expect(T(page, 'legal.rules.version')).toContainText('2026')
  })

  await step('P35.06', 'Rail de la barre latérale conservé au rechargement', async () => {
    await page.keyboard.press('[')
    await expect(T(page, 'sidebar.rail')).toBeVisible()
    await expect.poll(() => T(page, 'sidebar.rail').evaluate((el) => Math.round(el.getBoundingClientRect().width))).toBe(56)
    await page.reload()
    await expect(T(page, 'sidebar.rail')).toBeVisible()
    await page.keyboard.press('[')
    await expect(T(page, 'sidebar.rail')).toHaveCount(0)
  })

  await step('P35.07', 'Raccourcis', async () => {
    await T(page, 'sidebar.item.rules').focus()
    await page.keyboard.press('Shift+?')
    await expect(T(page, 'shortcuts.dialog')).toBeVisible()
    expect(await T(page, 'shortcuts.dialog').locator('tr, li, kbd').count()).toBeGreaterThanOrEqual(20)
    await page.keyboard.press('Escape')
    await expect(T(page, 'shortcuts.dialog')).toBeHidden()
    await expect(T(page, 'sidebar.item.rules')).toBeFocused()
  })

  await step('P35.08', 'Espace de travail sans session', async () => {
    await page.goto('/carte')
    await expect(page).toHaveURL(/\/connexion\?suite=%2Fcarte/)
    await expect(T(page, 'auth.login.screen')).toBeVisible()
  })

  await step('P35.08b', 'La connexion reprend l’adresse demandée', async () => {
    await page.goto('/nids')
    await expect(page).toHaveURL(/\/connexion\?suite=%2Fnids/)
    await T(page, 'auth.login.login').fill('obs_alice')
    await T(page, 'auth.login.password').fill(PASSWORD)
    await T(page, 'auth.login.submit').click()
    await expect(T(page, 'topbar.account')).toBeVisible()
    await expect(page).toHaveURL(/\/nids/, { timeout: 3000 })
  })
  mock.setUser(null)

  await step('P35.09', 'Connexion obs_alice et retour sur la carte', async () => {
    jsRequests.length = 0
    await signIn(page, 'obs_alice')
    await expect(page).toHaveURL(/\/carte/)
    await expect(T(page, 'ws.map')).toBeVisible()
    await expect(T(page, 'sidebar.group.field')).toBeVisible()
    await expect(T(page, 'sidebar.group.admin')).toHaveCount(0)
    expect(jsRequests.filter((u) => /admin/i.test(u))).toEqual([])
  })

  await step('P35.10', 'Palette : R12', async () => {
    await page.keyboard.press('Control+k')
    await T(page, 'palette.input').pressSequentially('R12')
    await expect(T(page, 'palette.result.0')).toContainText('Observation')
    await expect(T(page, 'palette.result.0')).toContainText('R12')
    await page.keyboard.press('Enter')
    await expect(T(page, 'panel.obs')).toBeVisible()
    await expect(page).toHaveURL(/fiche=/)
  })

  await step('P35.11', 'Accueil redirige vers la carte', async () => {
    await page.goto('/')
    await expect(page).toHaveURL(/\/carte/)
    await expect(T(page, 'ws.map')).toBeVisible()
  })
})
