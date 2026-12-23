import type { Page } from '@playwright/test'
import { test, expect, T, TOTP, mapReady, signIn } from './support/mock'

test.use({ mockOptions: { loggedIn: false, onboarding: true } })

const input = (page: Page, id: string) => page.locator(`input[data-testid="${id}"], [data-testid="${id}"] input`).first()
const tour = (page: Page) => T(page, 'onboarding.tour')

async function shown(page: Page, chapter: string, stepId: string) {
  await expect(tour(page)).toHaveAttribute('data-chapter', chapter)
  await expect(tour(page)).toHaveAttribute('data-step', stepId)
  await expect(tour(page)).toHaveAttribute('data-phase', 'shown')
}

async function logout(page: Page) {
  await T(page, 'topbar.account').click()
  await T(page, 'account.logout').click()
  await expect(T(page, 'auth.login.screen')).toBeVisible()
}

async function apart(page: Page) {
  const view = page.viewportSize()!
  await expect
    .poll(async () => {
      const [pop, ring] = await Promise.all([T(page, 'onboarding.popover').boundingBox(), T(page, 'onboarding.ring').boundingBox()])
      if (!pop || !ring) return 'missing'
      if (pop.x < ring.x + ring.width && ring.x < pop.x + pop.width && pop.y < ring.y + ring.height && ring.y < pop.y + pop.height) return 'overlap'
      if (pop.x < 0 || pop.y < 0 || pop.x + pop.width > view.width || pop.y + pop.height > view.height) return 'outside'
      return 'ok'
    })
    .toBe('ok')
}

const writes = (calls: { method: string; path: string }[]) => calls.filter((c) => c.method !== 'GET' && c.method !== 'HEAD' && !c.path.startsWith('/auth/'))

test('P56 Tutoriel d’accueil et visites guidées @web-mock', async ({ page, mock, step }) => {
  test.setTimeout(240_000)
  mock.state.users.find((u: { key: string }) => u.key === 'alice').role = 'data_manager'
  await step('P56.01', 'Premier login : la carte d’accueil apparaît sans voler le focus', async () => {
    await signIn(page, 'obs_alice')
    const welcome = T(page, 'onboarding.welcome')
    await expect(welcome).toBeVisible()
    await expect(welcome).toHaveAttribute('data-variant', 'member')
    await expect(welcome).toHaveAttribute('role', 'dialog')
    await expect(welcome).not.toHaveAttribute('aria-modal', 'true')
    await expect(welcome).toContainText('réservées aux membres')
    await expect(T(page, 'onboarding.checklist')).toHaveCount(0)
  })

  await step('P56.02', 'Commencer : visite « Prise en main », bulle annoncée et étiquetée', async () => {
    await T(page, 'onboarding.welcome.start').click()
    await expect(T(page, 'onboarding.welcome')).toHaveCount(0)
    await shown(page, 'basics', 'sidebar')
    const pop = T(page, 'onboarding.popover')
    await expect(pop).toHaveAttribute('role', 'dialog')
    await expect(pop).toHaveAttribute('aria-modal', 'false')
    await expect(pop).toHaveAccessibleName('La barre latérale')
    await expect(T(page, 'onboarding.count')).toContainText('1 / 6')
    await expect(T(page, 'onboarding.live')).toContainText('La barre latérale')
    await expect(page.locator('[data-testid="onboarding.popover"] h2')).toBeFocused()
    await apart(page)
  })

  await step('P56.03', 'Clavier : → avance, ← recule, [ accomplit l’étape « barre latérale »', async () => {
    await page.keyboard.press('ArrowRight')
    await shown(page, 'basics', 'toggle')
    await page.keyboard.press('ArrowLeft')
    await shown(page, 'basics', 'sidebar')
    await page.keyboard.press('ArrowRight')
    await shown(page, 'basics', 'toggle')
    await expect(T(page, 'sidebar.rail')).toHaveCount(0)
    await page.keyboard.press('[')
    await shown(page, 'basics', 'palette')
    await expect(T(page, 'sidebar.rail')).toBeVisible()
    await apart(page)
    await page.keyboard.press('[')
    await expect(T(page, 'sidebar.rail')).toHaveCount(0)
    await shown(page, 'basics', 'palette')
  })

  await step('P56.04', 'Ctrl+K ouvre la palette (visite masquée), Échap la ferme et passe à la suite', async () => {
    await page.keyboard.press('Control+k')
    await expect(T(page, 'palette.dialog')).toBeVisible()
    await expect(tour(page)).toHaveCount(0)
    await page.keyboard.press('Escape')
    await expect(T(page, 'palette.dialog')).toBeHidden()
    await shown(page, 'basics', 'shortcuts')
  })

  await step('P56.05', '? liste les raccourcis dont « Aide et tutoriels » ; Entrée termine la visite', async () => {
    await page.keyboard.press('?')
    await expect(T(page, 'shortcuts.dialog')).toContainText('Aide et tutoriels')
    await page.keyboard.press('Escape')
    await shown(page, 'basics', 'density')
    await expect(page).toHaveURL(/\/compte\/preferences/)
    await apart(page)
    await page.keyboard.press('Enter')
    await shown(page, 'basics', 'help')
    await expect(T(page, 'onboarding.next')).toHaveText(/Terminer/)
    await page.keyboard.press('Enter')
    await expect(tour(page)).toHaveCount(0)
    await expect(page).toHaveURL(/\/carte/)
    await expect(T(page, 'toast').last()).toContainText('Prise en main')
    await expect(T(page, 'onboarding.checklist')).toBeVisible()
    await expect(T(page, 'onboarding.checklist')).toContainText('2 sur 6')
  })

  const obsBefore = mock.state.observations.length
  const nestsBefore = mock.state.nests.length
  let mark = 0
  let lastEntry: string | null = null

  await step('P56.06', 'Exercice de saisie : bandeau, bulle « Exercice », Ctrl+Entrée simulé', async () => {
    lastEntry = await page.evaluate(() => Object.keys(localStorage).filter((k) => k.startsWith('sb.u.')).sort().map((k) => `${k}=${localStorage.getItem(k)}`).join('\n'))
    mark = mock.calls.length
    await page.keyboard.press('h')
    await expect(T(page, 'onboarding.dialog')).toBeVisible()
    await expect(T(page, 'onboarding.chapter.admin')).toHaveCount(0)
    await expect(T(page, 'onboarding.chapter.basics.state')).toHaveAttribute('data-state', 'done')
    await T(page, 'onboarding.chapter.entry.play').click()
    await shown(page, 'entry', 'position')
    await expect(T(page, 'onboarding.practice_banner')).toBeVisible()
    await expect(T(page, 'onboarding.practice_tag')).toBeVisible()
    await expect(input(page, 'entry.obs.position')).toBeFocused()
    await input(page, 'entry.obs.position').fill('48.68, 5.89')
    await page.keyboard.press('Tab')
    await shown(page, 'entry', 'species')
    await page.keyboard.press('Control+Enter')
    await expect(T(page, 'onboarding.notice')).toContainText('rien n’est envoyé')
    await expect(page).toHaveURL(/\/observations\/nouvelle/)
    expect(writes(mock.calls.slice(mark))).toEqual([])
  })

  await step('P56.07', 'Recharger au milieu de l’exercice : reprise à zéro, formulaire vide, rien d’envoyé', async () => {
    mock.state.tokenTtl = 2
    await page.reload()
    await shown(page, 'entry', 'position')
    await expect(T(page, 'onboarding.practice_banner')).toBeVisible()
    await expect(input(page, 'entry.obs.position')).toHaveValue('')
    expect(writes(mock.calls.slice(mark))).toEqual([])
  })

  await step('P56.07b', 'Pendant l’exercice : la session se renouvelle et le snapshot se lit, seules les écritures sont retenues', async () => {
    const alice = mock.state.users.find((u: { key: string }) => u.key === 'alice')
    const refreshed = () => mock.callsTo('POST', '/auth/refresh').filter((c: { status: number }) => c.status === 200).length
    const before = refreshed()
    await expect.poll(refreshed, { timeout: 10_000 }).toBeGreaterThan(before + 1)
    await expect(T(page, 'onboarding.practice_banner')).toBeVisible()
    await shown(page, 'entry', 'position')
    mock.state.tokenTtl = 900
    const snapshotWith = (token: string) =>
      page.evaluate(async (t) => (await fetch('/snapshot/manifest.json', { headers: { Authorization: `Bearer ${t}` } })).status, token)
    mock.expireAccess()
    const gen = mock.state.accessGen as number
    expect(await snapshotWith(`t-${alice.id}.${gen - 1}`)).toBe(401)
    expect(await snapshotWith(`t-${alice.id}.${gen}`)).toBe(200)
    const blocked = await page.evaluate(async () => {
      const api = performance.getEntriesByType('resource').map((e) => e.name).find((n) => n.includes('/api/v1/'))!
      const r = await fetch(`${api.slice(0, api.indexOf('/api/v1/'))}/api/v1/observations`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' })
      return { status: r.status, code: (await r.json()).code }
    })
    expect(blocked).toEqual({ status: 409, code: 'practice_mode' })
    expect(writes(mock.calls.slice(mark))).toEqual([])
  })

  await step('P56.08', 'Ctrl+Maj+Entrée sur l’étape d’enregistrement, fin de l’exercice : aucune écriture', async () => {
    for (const id of ['position', 'species', 'behaviour']) {
      await shown(page, 'entry', id)
      await T(page, 'onboarding.next').click()
    }
    await shown(page, 'entry', 'save')
    await T(page, 'entry.obs.save_new').click()
    await shown(page, 'entry', 'media')
    await page.keyboard.press('ArrowLeft')
    await shown(page, 'entry', 'save')
    await page.keyboard.press('Control+Shift+Enter')
    await shown(page, 'entry', 'media')
    await T(page, 'onboarding.next').click()
    await shown(page, 'entry', 'nest')
    await expect(page).toHaveURL(/\/nids\/nouveau/)
    await T(page, 'onboarding.next').click()
    await shown(page, 'entry', 'farmer')
    await T(page, 'onboarding.next').click()
    await shown(page, 'entry', 'done')
    await T(page, 'onboarding.next').click()
    await expect(tour(page)).toHaveCount(0)
    await expect(T(page, 'onboarding.practice_banner')).toHaveCount(0)
    await expect(page).toHaveURL(/\/carte/)
    expect(writes(mock.calls.slice(mark))).toEqual([])
    expect(mock.state.observations.length).toBe(obsBefore)
    expect(mock.state.nests.length).toBe(nestsBefore)
    const after = await page.evaluate(() => Object.keys(localStorage).filter((k) => k.startsWith('sb.u.')).sort().map((k) => `${k}=${localStorage.getItem(k)}`).join('\n'))
    expect(after).toBe(lastEntry)
    await mapReady(page)
    await T(page, 'onboarding.checklist').click()
    await expect(T(page, 'onboarding.checklist.task.record')).toHaveAttribute('data-done', 'false')
    await page.keyboard.press('Escape')
  })

  const fillNest = async () => {
    await page.goto('/nids/nouveau')
    await input(page, 'entry.nest.position').fill('48.7, 5.9')
    await input(page, 'entry.nest.species').click()
    await input(page, 'entry.nest.species').pressSequentially('cend')
    await page.keyboard.press('Enter')
  }

  await step('P56.09', 'Un vrai nid enregistré coche « Enregistrer une observation ou un nid » sans voler le focus de la barre latérale', async () => {
    await fillNest()
    const release = mock.hold(/^POST \/nests$/)
    await T(page, 'entry.nest.save').click()
    await expect.poll(() => mock.callsTo('POST', '/nests').length).toBe(1)
    await T(page, 'onboarding.checklist').click()
    const hide = T(page, 'onboarding.checklist.hide')
    await hide.focus()
    await expect(hide).toBeFocused()
    release()
    await expect.poll(() => mock.state.nests.length).toBe(nestsBefore + 1)
    await expect(page).toHaveURL(/\/nids\/[0-9a-f-]{36}$/)
    await expect(page.locator('[data-testid="nest.screen"] h1')).toBeVisible()
    await expect(T(page, 'onboarding.checklist.panel')).toBeVisible()
    await expect(hide).toBeFocused()
    await expect(page.locator('[data-testid="nest.screen"] h1')).not.toBeFocused()
    await expect(T(page, 'onboarding.checklist.task.record')).toHaveAttribute('data-done', 'true')
    await expect(T(page, 'onboarding.checklist')).toContainText('3 sur 6')
    await page.keyboard.press('Escape')
  })

  await step('P56.09b', 'Sans focus dans la barre latérale, la fiche du nid enregistré reçoit le focus sur son titre', async () => {
    await fillNest()
    await T(page, 'entry.nest.save').click()
    await expect(page).toHaveURL(/\/nids\/[0-9a-f-]{36}$/)
    await expect(page.locator('[data-testid="nest.screen"] h1')).toBeFocused()
  })

  await step('P56.10', 'Rejouer depuis la palette « Tutoriel : La carte », Échap rend le focus', async () => {
    await page.goto('/carte')
    await expect(T(page, 'ws.map')).toBeVisible()
    await page.keyboard.press('Control+k')
    await page.keyboard.type('Tutoriel')
    await expect(T(page, 'palette.action.tour_map')).toBeVisible()
    await expect(T(page, 'palette.action.tour_admin')).toHaveCount(0)
    await T(page, 'palette.action.tour_map').click()
    await shown(page, 'map', 'map')
    await apart(page)
    await page.keyboard.press('ArrowRight')
    await shown(page, 'map', 'legend')
    await page.keyboard.press('Escape')
    await expect(tour(page)).toHaveCount(0)
    await expect(page.locator('body')).not.toBeFocused()
    await page.keyboard.press('h')
    await expect(T(page, 'onboarding.chapter.map.state')).toHaveAttribute('data-state', 'progress')
    await expect(T(page, 'onboarding.chapter.map.play')).toHaveText(/Reprendre/)
    await T(page, 'onboarding.chapter.map.play').click()
    await shown(page, 'map', 'legend')
    await page.keyboard.press('Escape')
  })

  await step('P56.11', 'Le « ? » de la page lance son chapitre, saute une cible absente, Échap rend le focus', async () => {
    await page.goto('/compte/securite')
    await expect(T(page, 'topbar.tour')).toHaveAccessibleName(/Mon compte et la sécurité/)
    await T(page, 'topbar.tour').focus()
    await page.keyboard.press('Enter')
    await shown(page, 'account', 'mfa')
    await page.keyboard.press('ArrowRight')
    await shown(page, 'account', 'sessions')
    await page.keyboard.press('ArrowRight')
    await shown(page, 'account', 'tokens')
    await expect(T(page, 'onboarding.popover')).toContainText('Les jetons d’accès')
    await apart(page)
    await page.keyboard.press('Escape')
    await expect(tour(page)).toHaveCount(0)
    await expect(T(page, 'topbar.tour')).toBeFocused()
  })

  await step('P56.11b', 'Chapitre « Analyse » : l’aide IA de l’atelier puis la page Aide IA', async () => {
    await page.goto('/analyse')
    await expect(T(page, 'analysis.screen')).toBeVisible()
    await T(page, 'topbar.tour').click()
    await shown(page, 'analysis', 'filters')
    for (const id of ['tiles', 'charts', 'sql', 'saved', 'exports', 'ai']) {
      await T(page, 'onboarding.next').click()
      await shown(page, 'analysis', id)
    }
    await expect(page).toHaveURL(/\/sql/)
    await apart(page)
    await T(page, 'onboarding.next').click()
    await shown(page, 'analysis', 'ai_guide')
    await expect(page).toHaveURL(/\/analyse\/aide-ia/)
    await expect(T(page, 'onboarding.popover')).toContainText('jeton personnel')
    await apart(page)
    await page.keyboard.press('Escape')
    await expect(tour(page)).toHaveCount(0)
  })

  await step('P56.12', 'Rendu 1100 et 1440 px, clair et sombre, mouvement réduit', async () => {
    for (const [width, theme] of [[1100, 'dark'], [1100, 'light'], [1440, 'dark']] as const) {
      await page.setViewportSize({ width, height: 800 })
      await page.evaluate((t) => localStorage.setItem('sb.theme', t), theme)
      await page.emulateMedia({ reducedMotion: theme === 'dark' ? 'reduce' : 'no-preference', colorScheme: theme })
      await page.goto('/nids')
      await T(page, 'topbar.tour').click()
      await shown(page, 'nests', 'list')
      await expect(page.locator('html')).toHaveAttribute('data-theme', theme)
      await apart(page)
      if (theme === 'dark') {
        const duration = await T(page, 'onboarding.popover').evaluate((el) => getComputedStyle(el).transitionDuration)
        expect(duration.split(',').every((d) => parseFloat(d) === 0)).toBe(true)
      }
      await page.keyboard.press('Escape')
      await expect(tour(page)).toHaveCount(0)
    }
    await page.setViewportSize({ width: 1440, height: 900 })
    await page.evaluate(() => localStorage.setItem('sb.theme', 'light'))
    await page.emulateMedia({ reducedMotion: 'no-preference', colorScheme: 'light' })
  })

  await step('P56.13', 'Réinitialiser : états remis à « À découvrir », l’accueil revient', async () => {
    await page.goto('/carte')
    await expect(T(page, 'topbar.account')).toBeVisible()
    await page.keyboard.press('h')
    await expect(T(page, 'onboarding.dialog')).toBeVisible()
    await T(page, 'onboarding.reset').click()
    await T(page, 'onboarding.reset_confirm.ok').click()
    await expect(T(page, 'onboarding.dialog')).toBeHidden()
    await expect(T(page, 'onboarding.welcome')).toHaveAttribute('data-variant', 'member')
    await T(page, 'onboarding.welcome.later').click()
    await page.keyboard.press('h')
    for (const id of ['basics', 'entry', 'map']) await expect(T(page, `onboarding.chapter.${id}.state`)).toHaveAttribute('data-state', 'new')
    await page.keyboard.press('Escape')
  })

  await step('P56.14', 'Compte en attente : accueil réduit, seul le chapitre « Mon compte »', async () => {
    await logout(page)
    await signIn(page, 'obs_attente')
    const welcome = T(page, 'onboarding.welcome')
    await expect(welcome).toHaveAttribute('data-variant', 'pending')
    await expect(welcome).toContainText('carte d’adhérent')
    await expect(welcome).toContainText('l’analyse et les exports s’ouvrent à la validation')
    await expect(welcome).not.toContainText(/données ouvertes|publiques/i)
    await T(page, 'onboarding.welcome.later').click()
    await expect(welcome).toHaveCount(0)
    await page.keyboard.press('h')
    await expect(T(page, 'onboarding.chapter.account')).toBeVisible()
    for (const id of ['basics', 'entry', 'map', 'analysis', 'admin']) await expect(T(page, `onboarding.chapter.${id}`)).toHaveCount(0)
    await page.keyboard.press('Escape')
  })

  await step('P56.15', 'Administrateur : chapitre « Administration » dans l’aide et la palette', async () => {
    await logout(page)
    await signIn(page, 'admin_dan', { code: TOTP })
    await T(page, 'onboarding.welcome.later').click()
    await page.keyboard.press('Control+k')
    await page.keyboard.type('Tutoriel')
    await T(page, 'palette.action.tour_admin').click()
    await shown(page, 'admin', 'home')
    await page.keyboard.press('ArrowRight')
    await shown(page, 'admin', 'approvals')
    await apart(page)
    await page.keyboard.press('Escape')
    await page.keyboard.press('h')
    await expect(T(page, 'onboarding.chapter.admin.state')).toHaveAttribute('data-state', 'progress')
    await page.keyboard.press('Escape')
  })

  await step('P56.16', 'Glossaire depuis l’aide et la palette, recherche « taquet »', async () => {
    await page.keyboard.press('h')
    await expect(T(page, 'onboarding.dialog')).toBeVisible()
    await T(page, 'onboarding.glossary').click()
    await expect(page).toHaveURL(/\/glossaire$/)
    await expect(T(page, 'glossary.screen')).toBeVisible()
    await expect(T(page, 'glossary.entry.nest_type.hack')).toContainText('Élevage au taquet')
    await T(page, 'glossary.search').fill('TAQUET')
    await expect(T(page, 'glossary.entry.nest_type.hack')).toContainText('Élevage au taquet')
    await expect(T(page, 'glossary.entry.sheet_type.CPL')).toHaveCount(0)
    await T(page, 'glossary.search').fill('elevage')
    await expect(T(page, 'glossary.entry.nest_type.hack')).toBeVisible()
    await T(page, 'glossary.search').fill('cpl')
    await expect(T(page, 'glossary.entry.sheet_type.CPL')).toContainText('Couple cantonné (sans œufs ni poussins)')
    await T(page, 'glossary.search').fill('zzzzzz')
    await expect(T(page, 'glossary.empty')).toBeVisible()
    await page.goto('/carte')
    await page.keyboard.press('Control+k')
    await page.keyboard.type('Glossaire')
    await T(page, 'palette.action.glossary').click()
    await expect(T(page, 'glossary.screen')).toBeVisible()
  })
})
