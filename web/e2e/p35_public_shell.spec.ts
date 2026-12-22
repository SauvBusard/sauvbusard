import { test, expect, T, PASSWORD, signIn } from './support/mock'
import { expected } from './support/seed'

test('P35 Accueil public, navigation, palette @web-mock', async ({ page, mock, step }) => {
  const totals = expected.summary.y2026.totals as Record<string, number>
  const jsRequests: string[] = []
  page.on('request', (r) => {
    if (r.resourceType() === 'script') jsRequests.push(r.url())
  })

  await step('P35.01', 'Accueil anonyme', async () => {
    await page.goto('/')
    await expect(T(page, 'home.screen')).toBeVisible()
    await expect(T(page, 'sidebar')).toHaveCount(0)
    await expect(T(page, 'home.tile.observations')).toContainText(String(totals.observations))
    await expect(T(page, 'home.tile.nests_success')).toContainText(String(totals.nests_success))
    await expect(T(page, 'home.tile.fledged_total')).toContainText(String(totals.fledged_total))
    await expect(T(page, 'home.tile.nests_followed')).not.toContainText('–')
    await expect(T(page, 'home.map')).toBeVisible()
    await expect(T(page, 'home.snapshot_date')).toContainText(/données du \d{2}\/\d{2}\/\d{4}/)
    await expect(T(page, 'legal.footer.contact')).toBeVisible()
  })

  await step('P35.02', 'Explorer les données', async () => {
    await T(page, 'home.explore').click()
    await expect(page).toHaveURL(/\/analyse/)
    await expect(T(page, 'sidebar')).toBeVisible()
    await expect(T(page, 'sidebar.group.analysis')).toBeVisible()
    await expect(T(page, 'sidebar.item.data')).toBeVisible()
    await expect(T(page, 'sidebar.item.rules')).toBeVisible()
    await expect(T(page, 'sidebar.login')).toBeVisible()
    await expect(T(page, 'sidebar.group.field')).toHaveCount(0)
  })

  await step('P35.03', 'Palette : Atelier SQL', async () => {
    await page.keyboard.press('Control+k')
    await expect(T(page, 'palette.dialog')).toBeVisible()
    await T(page, 'palette.input').pressSequentially('sql')
    await expect(T(page, 'palette.item.0')).toContainText('Atelier SQL')
    await page.keyboard.press('Enter')
    await expect(page).toHaveURL(/\/sql/)
    await expect(T(page, 'sql.editor')).toBeVisible()
  })

  await step('P35.03b', 'Focus après navigation par la palette', async () => {
    await expect(page.locator('h1')).toBeFocused({ timeout: 1000 })
  })

  await step('P35.04', 'g puis d', async () => {
    await page.locator('body').click({ position: { x: 700, y: 5 } })
    await page.keyboard.press('g')
    await page.keyboard.press('d')
    await expect(page).toHaveURL(/\/donnees/)
    await expect(T(page, 'data.screen')).toBeVisible()
    await expect(T(page, 'topbar.breadcrumbs')).toContainText('Analyse')
    await expect(T(page, 'topbar.breadcrumbs')).toContainText('Données ouvertes')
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
    await page.goto('/analyse')
    if ((await T(page, 'sidebar.rail').count()) > 0) await T(page, 'sidebar.toggle').click()
  }
  const expectOpen = async () => {
    await expect(T(page, 'sidebar')).toBeVisible()
    await expect(T(page, 'sidebar.rail')).toHaveCount(0)
    await expect(T(page, 'sidebar.toggle')).toHaveAttribute('aria-expanded', 'true')
    await expect(T(page, 'sidebar.item.data')).toContainText('Données ouvertes')
    await expect.poll(() => T(page, 'sidebar').evaluate((el) => Math.round(el.getBoundingClientRect().width))).toBe(232)
    await expect.poll(() => page.locator('main').evaluate((el) => Math.round(el.getBoundingClientRect().left))).toBeGreaterThanOrEqual(232)
  }
  const expectRail = async () => {
    await expect(T(page, 'sidebar.rail')).toBeVisible()
    await expect(T(page, 'sidebar.toggle')).toHaveAttribute('aria-expanded', 'false')
    await expect.poll(() => T(page, 'sidebar.rail').evaluate((el) => Math.round(el.getBoundingClientRect().width))).toBe(56)
  }
  const sections = async () => {
    await T(page, 'sidebar.item.data').click()
    await expect(T(page, 'data.screen')).toBeVisible()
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
      await T(page, 'sidebar.item.data').click()
      await expect(T(page, 'data.screen')).toBeVisible()
      await expectRail()
      await page.reload()
      await expectRail()
    })
  }

  await step('P35.06d', '390 px : tiroir fermé à chaque navigation', async () => {
    await page.setViewportSize({ width: 390, height: 844 })
    await page.goto('/analyse')
    await expect(T(page, 'sidebar')).toHaveCount(0)
    await page.getByRole('button', { name: 'Menu', exact: true }).click()
    await expect(T(page, 'sidebar')).toBeVisible()
    await T(page, 'sidebar.item.data').click()
    await expect(page).toHaveURL(/\/donnees/)
    await expect(T(page, 'sidebar')).toHaveCount(0)
    await page.setViewportSize({ width: 1440, height: 900 })
  })

  await step('P35.07', 'Raccourcis', async () => {
    await T(page, 'sidebar.item.data').focus()
    await page.keyboard.press('Shift+?')
    await expect(T(page, 'shortcuts.dialog')).toBeVisible()
    expect(await T(page, 'shortcuts.dialog').locator('tr, li, kbd').count()).toBeGreaterThanOrEqual(20)
    await page.keyboard.press('Escape')
    await expect(T(page, 'shortcuts.dialog')).toBeHidden()
    await expect(T(page, 'sidebar.item.data')).toBeFocused()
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
