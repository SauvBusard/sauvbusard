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

  await step('P35.01b', 'Accueil : emblème et slogan ; une seule entrée de connexion hors en-tête et accroche', async () => {
    await expect(T(page, 'home.emblem')).toContainText('Recenser les busards, suivre leurs nids, protéger les nichées.')
    await expect(T(page, 'home.members').getByRole('link')).toHaveCount(0)
    await expect(T(page, 'home.install')).toHaveCount(0)
    await expect(T(page, 'home.install_link')).toBeVisible()
  })

  await step('P35.01c', '(390) Accueil : « Installer l’application » est l’action principale', async () => {
    await page.setViewportSize({ width: 390, height: 844 })
    await page.goto('/')
    await expect(T(page, 'home.install')).toBeVisible()
    await expect(T(page, 'home.install')).toHaveClass(/primary/)
    await expect(T(page, 'home.workspace')).not.toHaveClass(/primary/)
    await expect(T(page, 'home.emblem')).toBeHidden()
    await page.setViewportSize({ width: 1440, height: 900 })
  })

  await step('P35.01d', 'Adresse inconnue : « Page introuvable » avec suggestions', async () => {
    await page.goto('/cette-page-nexiste-pas')
    await expect(T(page, 'app.not_found')).toContainText('Page introuvable')
    await expect(T(page, 'app.not_found.map')).toBeVisible()
    await page.goto('/')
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

  const openedAt = async (width: number) => {
    await page.setViewportSize({ width, height: 800 })
    await page.evaluate(() => localStorage.removeItem('sb.u.sidebar'))
    await page.goto('/regles')
    if ((await T(page, 'sidebar.rail').count()) > 0) await T(page, 'sidebar.toggle').click()
  }
  const expectOpen = async () => {
    await expect(T(page, 'sidebar')).toBeVisible()
    await expect(T(page, 'sidebar.rail')).toHaveCount(0)
    await expect(T(page, 'sidebar.toggle')).toHaveAttribute('aria-expanded', 'true')
    await expect(T(page, 'sidebar.item.rules')).toContainText('Règles')
    await expect.poll(() => T(page, 'sidebar').evaluate((el) => Math.round(el.getBoundingClientRect().width))).toBe(232)
    await expect.poll(() => page.locator('main').evaluate((el) => Math.round(el.getBoundingClientRect().left))).toBeGreaterThanOrEqual(232)
  }
  const expectRail = async () => {
    await expect(T(page, 'sidebar.rail')).toBeVisible()
    await expect(T(page, 'sidebar.toggle')).toHaveAttribute('aria-expanded', 'false')
    await expect.poll(() => T(page, 'sidebar.rail').evaluate((el) => Math.round(el.getBoundingClientRect().width))).toBe(56)
  }
  const sections = async () => {
    await page.getByRole('link', { name: 'À propos' }).last().click()
    await expect(T(page, 'legal.about.screen')).toBeVisible()
    await expect(T(page, 'legal.about.app_store')).toHaveAttribute('href', 'https://apps.apple.com/fr/app/sauvbusard/id6850321501')
    await T(page, 'sidebar.item.rules').click()
    await expect(T(page, 'legal.rules.list')).toBeVisible()
  }

  for (const [id, width] of [['P35.06b', 1100], ['P35.06c', 1440]] as const) {
    await step(id, `${width} px : barre latérale ouverte ou fermée conservée entre sections et rechargements`, async () => {
      await openedAt(width)
      await expectOpen()
      await sections()
      await expectOpen()
      await page.reload()
      await expectOpen()
      await T(page, 'sidebar.toggle').click()
      await expectRail()
      await T(page, 'sidebar.item.rules').click()
      await expect(T(page, 'legal.rules.list')).toBeVisible()
      await expectRail()
      await page.reload()
      await expectRail()
    })
  }

  await step('P35.06d', '390 px : tiroir fermé à chaque navigation', async () => {
    await page.setViewportSize({ width: 390, height: 844 })
    await page.goto('/a-propos')
    await expect(T(page, 'sidebar')).toHaveCount(0)
    await page.getByRole('button', { name: 'Menu', exact: true }).click()
    await expect(T(page, 'sidebar')).toBeVisible()
    await T(page, 'sidebar.item.rules').click()
    await expect(page).toHaveURL(/\/regles/)
    await expect(T(page, 'sidebar')).toHaveCount(0)
    await page.setViewportSize({ width: 1440, height: 900 })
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
