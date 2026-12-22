import type { Page } from '@playwright/test'
import { test, expect, T, PASSWORD, signIn } from './support/mock'

const input = (page: Page, id: string) => page.locator(`input[data-testid="${id}"], textarea[data-testid="${id}"], [data-testid="${id}"] input, [data-testid="${id}"] textarea`).first()

test('P49 Reconnexion en place, garde de sortie, colonnes masquées, messages d’erreur @web-mock', async ({ page, mock, step }) => {
  const alice = mock.state.users.find((u: { key: string }) => u.key === 'alice')
  const rec = mock.state.observations.find((o: { author_id: string; deleted_at: string | null }) => o.author_id === alice.id && !o.deleted_at)
  const saved = () => mock.callsTo('PUT', `/observations/${rec.id}`).filter((c: { status: number }) => c.status >= 200 && c.status < 300)

  await step('P49.01', 'Session expirée pendant une saisie : fenêtre de reconnexion, saisie conservée', async () => {
    await signIn(page, 'obs_alice')
    mock.state.tokenTtl = 2
    await page.goto(`/observations/${rec.id}/modifier`)
    await expect(T(page, 'entry.obs.screen')).toBeVisible()
    await input(page, 'entry.obs.count').fill('13')
    mock.setUser(null)
    await expect(T(page, 'session.reauth')).toBeVisible()
    await expect(T(page, 'session.reauth')).toContainText('obs_alice')
    await expect(input(page, 'entry.obs.count')).toHaveValue('13')
    expect(saved()).toHaveLength(0)
  })

  await step('P49.02', 'Un autre compte est refusé, la saisie reste', async () => {
    await page.route('**/api/v1/auth/login', async (route) => {
      const body = JSON.parse(route.request().postData() ?? '{}')
      await route.fallback({ postData: JSON.stringify({ ...body, login: 'obs_bruno' }) })
    })
    await T(page, 'session.reauth.password').fill(PASSWORD)
    await T(page, 'session.reauth.submit').click()
    await expect(T(page, 'session.reauth.error')).toContainText('Reconnectez-vous avec le compte obs_alice')
    await expect(T(page, 'session.reauth')).toBeVisible()
    expect(saved()).toHaveLength(0)
    await page.unroute('**/api/v1/auth/login')
  })

  await step('P49.03', 'Bon compte : la requête en attente est rejouée une seule fois', async () => {
    await T(page, 'session.reauth.password').fill(PASSWORD)
    await T(page, 'session.reauth.submit').click()
    await expect(T(page, 'session.reauth')).toBeHidden()
    await expect(input(page, 'entry.obs.count')).toHaveValue('13')
    mock.state.tokenTtl = 900
    await page.keyboard.press('Control+Enter')
    await expect(page).not.toHaveURL(/modifier/)
    expect(saved()).toHaveLength(1)
    expect(rec.count).toBe(13)
  })

  await step('P49.04', 'Abandonner la saisie : retour à la connexion', async () => {
    mock.state.tokenTtl = 2
    await page.goto(`/observations/${rec.id}/modifier`)
    await input(page, 'entry.obs.count').fill('14')
    mock.setUser(null)
    await expect(T(page, 'session.reauth')).toBeVisible()
    await T(page, 'session.reauth.abandon').click()
    await expect(T(page, 'auth.login.screen')).toBeVisible()
    expect(rec.count).toBe(13)
    mock.state.tokenTtl = 900
  })

  await step.bug('P49.04b', 'Session expirée au moment d’enregistrer : la fenêtre de reconnexion s’ouvre', 'reconnexion-ignoree-pendant-l-enregistrement', async () => {
    await signIn(page, 'obs_alice', { next: `/observations/${rec.id}/modifier` })
    await input(page, 'entry.obs.count').fill('17')
    mock.setUser(null)
    await page.keyboard.press('Control+Enter')
    await expect(T(page, 'session.reauth')).toBeVisible({ timeout: 5000 })
  })

  await step('P49.05', 'Retour arrière avec saisie non enregistrée : confirmation, rester ou quitter', async () => {
    await signIn(page, 'obs_alice', { next: `/observations/${rec.id}` })
    await page.getByRole('button', { name: 'Modifier' }).first().click()
    await expect(T(page, 'entry.obs.screen')).toBeVisible()
    await input(page, 'entry.obs.count').fill('15')
    const messages: string[] = []
    page.once('dialog', (d) => {
      messages.push(d.message())
      void d.dismiss()
    })
    await page.goBack()
    await expect.poll(() => messages.length).toBe(1)
    expect(messages[0]).toContain('Des modifications ne sont pas enregistrées')
    await expect(T(page, 'entry.obs.screen')).toBeVisible()
    await expect(input(page, 'entry.obs.count')).toHaveValue('15')
    page.once('dialog', (d) => void d.accept())
    await page.goBack()
    await expect(T(page, 'entry.obs.screen')).toHaveCount(0)
    expect(rec.count).toBe(13)
  })

  await step('P49.06', 'Fermer l’onglet avec une saisie non enregistrée : avertissement du navigateur', async () => {
    await page.goto(`/observations/${rec.id}/modifier`)
    await input(page, 'entry.obs.count').fill('16')
    const prevented = await page.evaluate(() => {
      const event = new Event('beforeunload', { cancelable: true })
      window.dispatchEvent(event)
      return event.defaultPrevented
    })
    expect(prevented).toBe(true)
  })

  await step('P49.07', 'Colonnes masquées à 1024 px : indication puis « Tout afficher »', async () => {
    await page.setViewportSize({ width: 1024, height: 768 })
    await page.goto('/observations')
    await expect(T(page, 'grid')).toBeVisible()
    const cue = T(page, 'grid.hidden_cue')
    await expect(cue).toHaveText(/^\s*\d+ colonnes? masquées?\s*$/)
    const before = await page.locator('[role="columnheader"]').count()
    const hidden = Number(/\d+/.exec((await cue.textContent()) ?? '')?.[0])
    await T(page, 'grid.columns').click()
    await expect(T(page, 'grid.columns.show_all')).toContainText('Tout afficher')
    await T(page, 'grid.columns.show_all').click()
    await page.keyboard.press('Escape')
    await expect(cue).toHaveText('Masquer selon la largeur')
    await expect(page.locator('[role="columnheader"]')).toHaveCount(before + hidden)
    await cue.click()
    await expect(cue).toHaveText(/colonnes? masquées?/)
  })
})

const CASES: [number, RegExp][] = [
  [403, /pas les droits nécessaires/],
  [409, /Conflit : l’élément a changé/],
  [412, /modifié par quelqu’un d’autre/],
  [422, /valeurs sont invalides/],
  [429, /Trop de requêtes/],
  [500, /Erreur du serveur/],
  [502, /momentanément indisponible/],
  [503, /momentanément indisponible/],
  [504, /met trop de temps à répondre/],
]

test('P49 Messages d’erreur en français sur une fiche @web-mock', async ({ page, mock, step }) => {
  const rec = mock.state.observations.find((o: { deleted_at: string | null }) => !o.deleted_at)
  await signIn(page, 'obs_alice')
  const url = `**/api/v1/observations/${rec.id}`
  let status = 0

  await page.route(url, async (route) => {
    if (route.request().method() !== 'GET') return route.fallback()
    if (status === 0) return route.abort('failed')
    return route.fulfill({
      status,
      contentType: 'application/problem+json',
      body: JSON.stringify({ type: 'about:blank', title: 'Server exploded', status, code: 'x_unknown', detail: 'Unexpected English detail' }),
    })
  })

  await step('P49.08', 'Erreurs 403 à 504 : message français par statut, aucun texte du serveur', async () => {
    for (const [code, message] of CASES) {
      status = code
      await page.goto(`/observations/${rec.id}`)
      await expect(T(page, 'obs.error')).toContainText(message, { timeout: 20_000 })
      await expect(T(page, 'obs.error')).not.toContainText(/Server exploded|English/)
      await expect(page.getByRole('heading', { level: 1 })).toContainText('Impossible de charger l’observation')
    }
  })

  await step('P49.09', 'Erreur réseau : message français', async () => {
    status = 0
    await page.goto(`/observations/${rec.id}`)
    await expect(T(page, 'obs.error')).toContainText('Connexion impossible au serveur', { timeout: 20_000 })
  })

  await step('P49.10', 'Erreur 404 : fiche introuvable en français', async () => {
    status = 404
    await page.goto(`/observations/${rec.id}`)
    await expect(T(page, 'obs.not_found')).toBeVisible({ timeout: 20_000 })
    await expect(T(page, 'obs.not_found')).not.toContainText(/Server exploded|English/)
  })
})
