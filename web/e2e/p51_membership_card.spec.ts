import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import type { Page, Route } from '@playwright/test'
import { test, expect } from './support/step'
import { test as mockTest, expect as mockExpect, T, signIn, PASSWORD } from './support/mock'
import { BASE_NOW } from './support/mock/fixtures.js'
import { fillIdentity, tid } from './support/web'
import { ids, password } from './support/seed'
import { runDir } from './support/real'
import { oddFile } from './support/oddImages'
import { adminLogin, api, call, cardBytes, cardFile, hasExif, isJpeg, multipart, putCard, sessionToken, storedCards, token } from './support/card'

const webUrl = process.env.QA_WEB_URL ?? 'http://127.0.0.1:18789'
const runTag = Date.now().toString(36)
const pseudo = `qa_carte_${runTag}`
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64')
const today = new Intl.DateTimeFormat('fr-FR', { timeZone: 'Europe/Paris', day: '2-digit', month: '2-digit', year: 'numeric' }).format(new Date())
const OBS = { card: ids.USER_OBS_CARTE!, none: ids.USER_OBS_SANS_CARTE!, asked: ids.USER_OBS_CARTE_DEMANDEE!, active: ids.USER_OBS_CARTE_ACTIVE!, expired: ids.USER_OBS_CARTE_EXPIREE! }

async function pixelStats(page: Page, testid: string): Promise<{ w: number; h: number; mean: number }> {
  return tid(page, testid).evaluate(async (node) => {
    const img = node as HTMLImageElement
    await img.decode()
    const canvas = document.createElement('canvas')
    canvas.width = 64
    canvas.height = 64
    const ctx = canvas.getContext('2d')!
    ctx.drawImage(img, 0, 0, 64, 64)
    const data = ctx.getImageData(0, 0, 64, 64).data
    let sum = 0
    for (let i = 0; i < data.length; i += 4) sum += (data[i]! + data[i + 1]! + data[i + 2]!) / 3
    return { w: img.naturalWidth, h: img.naturalHeight, mean: sum / (data.length / 4) }
  })
}

async function expectRendered(page: Page, testid: string): Promise<{ w: number; h: number }> {
  const img = tid(page, testid)
  await expect(img).toBeVisible()
  await expect.poll(() => img.evaluate((n) => (n as HTMLImageElement).complete && (n as HTMLImageElement).naturalWidth), { timeout: 15_000 }).toBeGreaterThan(0)
  const stats = await pixelStats(page, testid)
  expect(stats.w).toBeGreaterThan(0)
  expect(stats.h).toBeGreaterThan(0)
  expect(stats.mean, 'image rendue noire').toBeGreaterThan(120)
  return stats
}

const cors = (route: Route) => ({ 'access-control-allow-origin': new URL(route.request().url()).origin === webUrl ? webUrl : new URL(webUrl).origin, 'access-control-allow-credentials': 'true' })

async function logoutUi(page: Page) {
  await tid(page, 'topbar.account').click()
  await tid(page, 'account.logout').click()
  await expect(tid(page, 'auth.login.screen')).toBeVisible()
}

async function loginUi(page: Page, pseudonym: string) {
  await page.goto('/connexion')
  await tid(page, 'auth.login.login').fill(pseudonym)
  await tid(page, 'auth.login.password').fill(password)
  await tid(page, 'auth.login.password').press('Enter')
  await expect(tid(page, 'topbar.account')).toBeVisible()
}

test('P51 Carte d’adhérent LPO sur le serveur réel @web', async ({ page: admin, browser, context: adminContext, step }) => {
  const userContext = await browser.newContext({ baseURL: webUrl, locale: 'fr-FR', timezoneId: 'Europe/Paris', viewport: { width: 1440, height: 900 } })
  const user = await userContext.newPage()
  const shot = (id: string) => user.screenshot({ path: join(runDir, 'web', `${id}-user.png`) }).catch(() => undefined)
  const adminToken = () => sessionToken(adminContext)
  let qaId = ''
  let cardsBefore: string[] | null = null

  await step('P51.01', 'Inscription sans carte : bouton désactivé et explication', async () => {
    await user.goto('/connexion')
    await tid(user, 'auth.login.to_register').click()
    await fillIdentity(user, pseudo)
    await tid(user, 'auth.register.pseudonym').fill(pseudo)
    await tid(user, 'auth.register.password').fill(password)
    await tid(user, 'auth.register.consent').check()
    await tid(user, 'auth.register.rules').check()
    await expect(tid(user, 'auth.register.card')).toBeVisible()
    await expect(tid(user, 'auth.register.submit')).toBeDisabled()
    await expect(tid(user, 'auth.register.submit.hint')).toHaveText('Ajoutez votre carte d’adhérent et cochez les deux engagements pour continuer')
    await shot('P51.01')
  })

  await step('P51.02', 'Image trop petite refusée avant l’envoi', async () => {
    await tid(user, 'auth.register.card.input').setInputFiles(cardFile('membership_card_tiny.jpg'))
    await expect(tid(user, 'auth.register.card.error')).toHaveText('Image trop petite : photographiez la carte de plus près.')
    await expect(tid(user, 'auth.register.card.preview')).toHaveCount(0)
    await expect(tid(user, 'auth.register.submit')).toBeDisabled()
  })

  await step('P51.02b', 'Formats atypiques : HEIC, PDF et fichier vide nommés, PNG transparent accepté', async () => {
    const input = tid(user, 'auth.register.card.input')
    const error = tid(user, 'auth.register.card.error')
    await input.setInputFiles(oddFile('heic.heic'))
    await expect(error).toContainText('ce navigateur ne gère pas ce format')
    await expect(tid(user, 'auth.register.card.preview')).toHaveCount(0)
    await input.setInputFiles(oddFile('document.pdf'))
    await expect(error).toContainText('n’est pas une image')
    await input.setInputFiles(oddFile('empty.bin'))
    await expect(error).toContainText('Le fichier est vide')
    await expect(tid(user, 'auth.register.submit')).toBeDisabled()
    await input.setInputFiles(oddFile('png_alpha.png'))
    await expect(tid(user, 'auth.register.card.preview')).toBeVisible()
    await expect(error).toHaveCount(0)
  })

  await step('P51.03', 'Carte choisie, retouchée (pivotée) : aperçu prêt', async () => {
    await tid(user, 'auth.register.card.input').setInputFiles(cardFile('membership_card.jpg'))
    const preview = tid(user, 'auth.register.card.preview')
    await expect(preview).toBeVisible()
    await expect(tid(user, 'auth.register.card.error')).toHaveCount(0)
    await expect.poll(() => preview.evaluate((n) => (n as HTMLImageElement).naturalWidth > (n as HTMLImageElement).naturalHeight)).toBe(true)
    await tid(user, 'auth.register.card.edit').click()
    await expect(tid(user, 'editor.screen')).toBeVisible()
    await tid(user, 'editor.rotate').click()
    await expect(tid(user, 'editor.preview')).toHaveAttribute('data-rotation', '90')
    await tid(user, 'editor.done').click()
    await expect(tid(user, 'editor.screen')).toBeHidden()
    await expect.poll(() => preview.evaluate((n) => (n as HTMLImageElement).naturalWidth < (n as HTMLImageElement).naturalHeight)).toBe(true)
    await expect(user.getByText('Carte prête à l’envoi')).toBeVisible()
    await expect(tid(user, 'auth.register.submit')).toBeEnabled()
    await shot('P51.03')
  })

  await step('P51.04', 'Envoi coupé (503) : codes de secours affichés, échec signalé, « Réessayer »', async () => {
    let puts = 0
    await user.route('**/api/v1/me/membership-card', async (route) => {
      if (route.request().method() !== 'PUT') return route.continue()
      puts++
      await route.fulfill({ status: 503, contentType: 'application/problem+json', headers: cors(route), body: JSON.stringify({ type: 'about:blank', title: 'Indisponible', status: 503, code: 'unavailable' }) })
    })
    await tid(user, 'auth.register.submit').click()
    await expect(tid(user, 'auth.recovery_codes.screen')).toBeVisible()
    await expect(tid(user, 'auth.recovery_codes.list').locator('li')).toHaveCount(10)
    await expect(tid(user, 'auth.recovery_codes.card_status')).toContainText('Votre carte n’a pas pu être envoyée. Vous pourrez la renvoyer depuis l’écran suivant.')
    await expect(tid(user, 'auth.recovery_codes.card_retry')).toBeVisible()
    expect(puts).toBeGreaterThan(0)
    await shot('P51.04')
  })

  await step('P51.05', 'Écran d’attente : carte à envoyer', async () => {
    await tid(user, 'auth.recovery_codes.confirm').check()
    await tid(user, 'auth.recovery_codes.continue').click()
    await expect(tid(user, 'gate.pending')).toBeVisible()
    await expect(tid(user, 'gate.pending.card.status')).toContainText('Il reste à envoyer votre carte d’adhérent LPO : un administrateur ne peut pas valider votre compte sans elle.')
    await expect(tid(user, 'gate.pending.card.pick')).toHaveText(/Envoyer ma carte/)
    const bearer = await token(pseudo)
    const me = await call('/me', bearer)
    expect(me.json.membership_card.state).toBe('missing')
    qaId = me.json.id
  })

  await step('P51.06', 'Envoi depuis l’écran d’attente : progression puis carte envoyée', async () => {
    await user.unroute('**/api/v1/me/membership-card')
    await tid(user, 'gate.pending.card.input').setInputFiles(cardFile('membership_card.jpg'))
    await expect(tid(user, 'gate.pending.card.preview')).toBeVisible()
    await tid(user, 'gate.pending.card.send').click()
    await expect(tid(user, 'gate.pending.card.status')).toContainText(/Carte d’adhérent envoyée le \d{2}\/\d{2}\/\d{4}\. Un administrateur va la vérifier\./)
    await expect(tid(user, 'gate.pending.card.pick')).toHaveText(/Remplacer la carte/)
    const me = await call('/me', await token(pseudo))
    expect(me.json.membership_card.state).toBe('submitted')
    expect(me.json.status).toBe('pending')
    await shot('P51.06')
  })

  await step('P51.07', '(test) Envoi par l’API : sans jeton, PNG, trop gros, trop petit, EXIF retiré', async () => {
    const bearer = await token(pseudo)
    expect((await putCard(null, cardBytes('membership_card.jpg'))).status).toBe(401)
    expect((await call('/me/membership-card', null)).status).toBe(401)
    const png = await putCard(bearer, PNG, 'image/png')
    expect([png.status, png.code]).toEqual([422, 'media_unsupported_format'])
    const huge = Buffer.concat([cardBytes('membership_card.jpg').subarray(0, 2), Buffer.alloc(2 * 1024 * 1024 + 1, 1)])
    const big = await putCard(bearer, huge)
    expect(big.status).toBe(413)
    const tiny = await putCard(bearer, cardBytes('membership_card_tiny.jpg'))
    expect([tiny.status, tiny.code]).toEqual([422, 'media_dimensions_exceeded'])
    const withExif = cardBytes('membership_card_2.jpg')
    expect(hasExif(withExif)).toBe(true)
    const ok = await putCard(bearer, withExif)
    expect(ok.status).toBe(200)
    expect(ok.json.state).toBe('submitted')
    const mine = await call('/me/membership-card', bearer)
    expect(mine.status).toBe(200)
    expect(mine.headers.get('content-type')).toBe('image/jpeg')
    expect(isJpeg(mine.body)).toBe(true)
    expect(hasExif(mine.body)).toBe(false)
    expect(mine.body.includes(Buffer.from('GPS'))).toBe(false)
    expect(storedCards(), 'QA_PHOTO_DIR absent : lancer par qa/run.sh').not.toBeNull()
    cardsBefore = storedCards()
  })

  const queries: URL[] = []
  admin.on('request', (r) => {
    const u = new URL(r.url())
    if (u.pathname.endsWith('/admin/users')) queries.push(u)
  })

  await step('P51.08', 'Administrateur : carte manquante, « Valider » désactivé, refus 409 (unitaire et en lot)', async () => {
    await adminLogin(admin)
    await admin.goto('/admin/validations')
    await tid(admin, 'admin.approvals.filter.missing').click()
    const row = tid(admin, `admin.approvals.row.${OBS.none}`)
    await expect(row).toBeVisible()
    await expect(tid(admin, `admin.approvals.card.${OBS.none}`)).toHaveText('Carte manquante')
    await expect(tid(admin, `admin.approvals.row.${OBS.card}`)).toHaveCount(0)
    const approve = tid(admin, `admin.approvals.approve.${OBS.none}`)
    await expect(approve).toBeDisabled()
    const why = tid(admin, `admin.approvals.blocked_reason.${OBS.none}`)
    await expect(approve.locator('xpath=..')).toHaveAttribute('title', 'Impossible de valider : la carte d’adhérent n’a pas été envoyée.')
    await expect(approve.locator('xpath=..')).toHaveAttribute('tabindex', '0')
    await expect(approve.locator('xpath=..')).toHaveAttribute('aria-describedby', `admin.approvals.blocked_reason.${OBS.none}`)
    await expect(why).toHaveText('Impossible de valider : la carte d’adhérent n’a pas été envoyée.')
    await tid(admin, `admin.approvals.more.${OBS.none}`).click()
    await expect(tid(admin, `admin.approvals.reject.${OBS.none}`)).toBeVisible()
    await expect(tid(admin, `admin.approvals.view_card.${OBS.none}`)).toHaveCount(0)
    await admin.keyboard.press('Escape')

    const bearer = await adminToken()
    const single = await call(`/admin/users/${OBS.none}/status`, bearer, { method: 'PUT', body: JSON.stringify({ status: 'active', reason: null }) })
    expect([single.status, single.code]).toEqual([409, 'membership_card_missing'])
    const bulk = await call('/admin/users/bulk', bearer, { method: 'POST', body: JSON.stringify({ action: 'approve', user_ids: [OBS.none, OBS.asked], reason: null }) })
    expect(bulk.status).toBe(200)
    expect(bulk.json.results.map((r: { ok: boolean; error?: { code: string } }) => [r.ok, r.error?.code])).toEqual([[false, 'membership_card_missing'], [false, 'membership_card_missing']])

    await tid(admin, 'admin.approvals.filter.all').click()
    await tid(admin, `admin.approvals.select.${OBS.none}`).click()
    await tid(admin, `admin.approvals.select.${OBS.asked}`).click()
    await tid(admin, 'admin.approvals.bulk_approve').click()
    await expect(tid(admin, 'toast').filter({ hasText: '0 compte(s) validé(s), 2 en échec.' })).toBeVisible()
    const refusals = admin.getByRole('alert').filter({ hasText: 'Impossible de valider : la carte d’adhérent n’a pas été envoyée.' })
    await expect(refusals).toHaveCount(2)
    for (const id of [OBS.none, OBS.asked]) {
      const notice = tid(admin, `admin.approvals.row_error.${id}`)
      await expect(notice).toContainText('Impossible de valider : la carte d’adhérent n’a pas été envoyée.')
      await expect(notice).toBeInViewport({ ratio: 1 })
      await expect(tid(admin, `admin.approvals.row.${id}`).locator(`[data-testid="admin.approvals.row_error.${id}"]`)).toHaveCount(0)
      const clipped = await notice.evaluate((el) => [...el.querySelectorAll('*'), el].some((n) => n.scrollHeight > n.clientHeight + 1 || n.scrollWidth > n.clientWidth + 1))
      expect(clipped, 'message de refus coupé').toBe(false)
    }
    await expect(row).toBeVisible()
    await expect(tid(admin, `admin.approvals.row.${OBS.asked}`)).toBeVisible()
    const after = await call(`/admin/users/${OBS.none}`, await adminToken())
    expect(after.json.status).toBe('pending')
  })

  await step('P51.08b', 'Filtres de la file interrogent le serveur (carte manquante, à vérifier, demandée)', async () => {
    const rows = admin.locator('[data-testid^="admin.approvals.row."]')
    const heading = tid(admin, 'admin.approvals.screen').getByRole('heading', { level: 1 })
    const only = async (filter: string, state: string, shown: string, hidden: string[]) => {
      await tid(admin, `admin.approvals.filter.${filter}`).click()
      await expect(tid(admin, `admin.approvals.row.${shown}`)).toBeVisible()
      for (const id of hidden) await expect(tid(admin, `admin.approvals.row.${id}`)).toHaveCount(0)
      const total = await rows.count()
      await expect(heading).toContainText(`(${total})`)
      expect(queries.some((u) => u.searchParams.get('membership_card') === state && u.searchParams.get('status') === 'pending'), `requête membership_card=${state}`).toBe(true)
    }
    await only('missing', 'missing', OBS.none, [OBS.asked, OBS.card])
    await only('requested', 'requested', OBS.asked, [OBS.none, OBS.card])
    await only('to_verify', 'submitted', OBS.card, [OBS.none, OBS.asked])
    await tid(admin, 'admin.approvals.filter.all').click()
    await expect(tid(admin, `admin.approvals.row.${OBS.none}`)).toBeVisible()
    await expect(tid(admin, `admin.approvals.row.${OBS.card}`)).toBeVisible()
  })

  await step('P51.09', 'Visionneuse (touche c) : image réellement rendue, flux authentifié sans cache', async () => {
    await tid(admin, 'admin.approvals.filter.to_verify').click()
    const row = tid(admin, `admin.approvals.row.${OBS.card}`)
    await expect(row).toBeVisible()
    await expect(tid(admin, `admin.approvals.card.${OBS.card}`)).toHaveText('Carte à vérifier')
    const fetched = admin.waitForResponse((r) => r.url().endsWith(`/admin/users/${OBS.card}/membership-card`) && r.request().method() === 'GET')
    await row.locator('[data-col="wait"]').click()
    await admin.keyboard.press('c')
    await expect(tid(admin, 'admin.card_viewer.dialog')).toBeVisible()
    const response = await fetched
    expect(response.status()).toBe(200)
    expect(response.headers()['cache-control']).toContain('no-store')
    expect(response.headers()['x-content-type-options']).toBe('nosniff')
    expect(response.headers()['content-disposition']).toMatch(/^inline/)
    expect(response.headers()['referrer-policy']).toBe('no-referrer')
    expect(response.headers()['content-type']).toBe('image/jpeg')
    const size = await expectRendered(admin, 'admin.card_viewer.image')
    expect(size).toMatchObject({ w: 1600, h: 1000 })
    expect(await tid(admin, 'admin.card_viewer.image').getAttribute('src')).toMatch(/^blob:/)
    await expect(tid(admin, 'admin.card_viewer.dialog')).toContainText('Carte d’adhérent de @obs_carte')
    await expect(tid(admin, 'admin.card_viewer.dialog')).toContainText('Visible des seuls administrateurs ; chaque consultation est journalisée.')
    const body = await response.body()
    expect(isJpeg(body)).toBe(true)
    expect(hasExif(body)).toBe(false)
    await expect(tid(admin, 'admin.card_viewer.error')).toHaveCount(0)
  })

  await step('P51.10', 'Visionneuse : zoom au clavier, rotation, ajuster', async () => {
    const img = tid(admin, 'admin.card_viewer.image')
    await admin.keyboard.press('+')
    await admin.keyboard.press('+')
    await expect(tid(admin, 'admin.card_viewer.announce')).toHaveText('Zoom 200 %')
    await expect(img).toHaveAttribute('data-zoom', '2')
    await admin.keyboard.press('t')
    await expect(img).toHaveAttribute('data-turns', '1')
    await tid(admin, 'admin.card_viewer.fit').click()
    await expect(img).toHaveAttribute('data-zoom', '1')
    await expect(tid(admin, 'admin.card_viewer.announce')).toHaveText('Image ajustée')
    await admin.keyboard.press('-')
    await expect(img).toHaveAttribute('data-zoom', '1')
    await tid(admin, 'admin.card_viewer.zoom_in').click()
    await admin.keyboard.press('0')
    await expect(img).toHaveAttribute('data-zoom', '1')
  })

  await step('P51.11', '« Valider » depuis la visionneuse : compte validé, carte vérifiée par admin_dan', async () => {
    await tid(admin, 'admin.card_viewer.approve').click()
    await expect(tid(admin, `admin.approvals.row.${OBS.card}`)).toHaveCount(0)
    const user = await call(`/admin/users/${OBS.card}`, await adminToken())
    expect(user.json.status).toBe('active')
    expect(user.json.membership_card).toMatchObject({ state: 'verified', verified_by_pseudonym: 'admin_dan', file_stored: true })
    expect(user.json.membership_card.verified_at).toBeTruthy()
  })

  await step('P51.12', 'Demande d’une nouvelle carte (motif « non valide ») sur un compte en attente', async () => {
    await tid(admin, 'admin.approvals.filter.all').click()
    const badge = tid(admin, `admin.approvals.card.${OBS.asked}`)
    await expect(badge).toHaveText('Nouvelle carte demandée')
    await tid(admin, `admin.approvals.more.${OBS.asked}`).click()
    await tid(admin, `admin.approvals.view_card.${OBS.asked}`).click()
    await expectRendered(admin, 'admin.card_viewer.image')
    await expect(tid(admin, 'admin.card_viewer.approve')).toBeDisabled()
    await tid(admin, 'admin.card_viewer.request').click()
    await expect(tid(admin, 'admin.card_request.dialog')).toBeVisible()
    await tid(admin, 'admin.card_request.reason.option.invalid').click()
    await tid(admin, 'admin.card_request.submit').click()
    await expect(tid(admin, 'toast').filter({ hasText: 'Nouvelle carte demandée.' })).toBeVisible()
    await expect(badge).toBeVisible()
    await expect(tid(admin, `admin.approvals.approve.${OBS.asked}`)).toBeDisabled()
    const holder = await token('obs_carte_demandee')
    const events = await call('/me/security-events', holder)
    expect(events.json.some((e: { kind: string; membership_card_reason: string }) => e.kind === 'membership_card_requested' && e.membership_card_reason === 'invalid')).toBe(true)
    const me = await call('/me', holder)
    expect(me.json.membership_card).toMatchObject({ state: 'requested', resubmit_reason: 'invalid' })
    expect(me.json.status).toBe('pending')
  })

  await step('P51.13', 'Refus du compte inscrit : la carte reste stockée', async () => {
    const row = tid(admin, `admin.approvals.row.${qaId}`)
    await expect(row).toBeVisible()
    await row.locator('[data-col="wait"]').click()
    await admin.keyboard.press('r')
    await tid(admin, 'admin.approvals.reason').fill('Doublon')
    await tid(admin, 'admin.confirm').click()
    await expect(row).toHaveCount(0)
    const bearer = await adminToken()
    const kept = await call(`/admin/users/${qaId}/membership-card`, bearer)
    expect(kept.status).toBe(200)
    expect(isJpeg(kept.body)).toBe(true)
    const record = await call(`/admin/users/${qaId}`, bearer)
    expect(record.json).toMatchObject({ status: 'rejected', status_reason: 'Doublon' })
    expect(record.json.membership_card.file_stored).toBe(true)
    if (cardsBefore) expect(storedCards()).toHaveLength(cardsBefore.length)
  })

  await step('P51.14', 'Accueil : « Cartes à vérifier : 1 » puis liste filtrée', async () => {
    await admin.goto('/admin')
    await expect(tid(admin, 'admin.summary.cards_to_review.value')).toHaveText('1')
    await tid(admin, 'admin.summary.cards_to_review').getByRole('link').click()
    await expect(admin).toHaveURL(/carte=/)
    await expect(tid(admin, `admin.users.row.${OBS.active}`)).toBeVisible()
    await expect(tid(admin, `admin.users.row.${OBS.expired}`)).toHaveCount(0)
    await expect(tid(admin, 'admin.users.filter.card')).not.toHaveValue('')
    const storage = await call('/admin/storage', await adminToken())
    expect(storage.json.membership_cards_bytes).toBeGreaterThan(0)
    await admin.goto('/admin/stockage')
    await expect(tid(admin, 'admin.storage.cards')).toHaveText(/[1-9]/)
  })

  await step('P51.15', 'Fiche d’un compte actif : voir la carte, « Marquer comme vérifiée »', async () => {
    await admin.goto(`/admin/utilisateurs/${OBS.active}`)
    await expect(tid(admin, 'admin.user.card')).toContainText(/Carte reçue le \d{2}\/\d{2}\/\d{4}, à vérifier/)
    await expect(tid(admin, 'admin.user.card')).toContainText('précédente carte vérifiée le')
    await tid(admin, 'admin.user.card.view').click()
    await expectRendered(admin, 'admin.card_viewer.image')
    await admin.keyboard.press('Escape')
    await expect(tid(admin, 'admin.card_viewer.dialog')).toBeHidden()
    await tid(admin, 'admin.user.card.verify').click()
    await expect(tid(admin, 'admin.user.card')).toHaveText(`Carte vérifiée le ${today} par admin_dan`)
    await admin.goto('/admin')
    await expect(tid(admin, 'admin.summary.cards_to_review')).toHaveCount(0)
    const summary = await call('/admin/summary', await adminToken())
    expect(summary.json.membership_cards_to_review).toBe(0)
  })

  await step('P51.16', 'Fiche d’un compte actif : nouvelle carte demandée (motif « expirée »)', async () => {
    await admin.goto(`/admin/utilisateurs/${OBS.expired}`)
    await expect(tid(admin, 'admin.user.card')).toContainText(/Carte vérifiée le \d{2}\/\d{2}\/\d{4} par admin_dan/)
    await tid(admin, 'admin.user.card.request').click()
    await tid(admin, 'admin.card_request.reason.option.expired').click()
    await tid(admin, 'admin.card_request.submit').click()
    await expect(tid(admin, 'admin.user.card')).toContainText(/Nouvelle carte demandée le \d{2}\/\d{2}\/\d{4} : Carte expirée/)
    await expect(tid(admin, 'admin.user.status')).toContainText(/Actif/)
    const record = await call(`/admin/users/${OBS.expired}`, await adminToken())
    expect(record.json.status).toBe('active')
    expect(record.json.membership_card.state).toBe('requested')
  })

  await step('P51.17', 'Journal : consultation, vérification, demande ; aucun détail ne contient la carte', async () => {
    await admin.goto('/admin/journal')
    await expect(tid(admin, 'admin.audit.tab.events')).toBeVisible()
    const rows = tid(admin, 'admin.audit.row.0').locator('xpath=..')
    await expect(rows.getByText(/^a consulté la carte d’adhérent de \w+$/).first()).toBeVisible()
    await expect(rows.getByText(/^a vérifié la carte d’adhérent de \w+$/).first()).toBeVisible()
    await expect(rows.getByText(/^a demandé une nouvelle carte à \w+ \(carte expirée\)$/).first()).toBeVisible()
    await expect(rows.getByText('Motif : Carte expirée : envoyez la carte de l’année en cours').first()).toBeVisible()
    await expect(rows.getByText('Carte d’adhérent : Vérifiée').first()).toBeVisible()
    await expect(rows.getByText(/membership/i)).toHaveCount(0)
    await admin.goto('/admin')
    await expect(tid(admin, 'admin.summary.events')).toContainText('a consulté la carte d’adhérent de')
    await expect(tid(admin, 'admin.summary.events')).toContainText('a demandé une nouvelle carte à')
    const events = await call('/admin/events?limit=100', await adminToken())
    const cardEvents = events.json.items.filter((e: { action: string }) => e.action.startsWith('membership_card_'))
    expect(cardEvents.map((e: { action: string }) => e.action)).toEqual(expect.arrayContaining(['membership_card_viewed', 'membership_card_verified', 'membership_card_requested']))
    const dump = JSON.stringify(events.json)
    expect(dump).not.toContain('membership-cards')
    expect(dump).not.toContain('/9j/')
    for (const e of cardEvents) expect(e.action === 'membership_card_requested' ? Object.keys(e.detail) : Object.keys(e.detail)).toEqual(e.action === 'membership_card_requested' ? ['reason'] : [])
    const approved = events.json.items.find((e: { action: string; target_id: string }) => e.action === 'user_approved' && e.target_id === OBS.card)
    expect(approved.detail.membership_card).toBe('verified')
  })

  await userContext.clearCookies()
  const second = await userContext.newPage()
  await step('P51.18', 'Compte actif avec carte demandée : bandeau non bloquant', async () => {
    await loginUi(second, 'obs_carte_expiree')
    await expect(second).toHaveURL(/\/carte/)
    await expect(tid(second, 'ws.map')).toBeVisible()
    await expect(tid(second, 'banner.membership_card')).toContainText('Un administrateur demande une nouvelle carte d’adhérent : Carte expirée : envoyez la carte de l’année en cours.')
    await expect(tid(second, 'sidebar.group.field')).toBeVisible()
    await second.goto('/nids')
    await expect(tid(second, 'ws.table')).toBeVisible()
    await second.screenshot({ path: join(runDir, 'web', 'P51.18-user.png') })
  })

  await step('P51.19', 'Remplacement par le compte actif : confirmation, état « en attente », visionneuse du titulaire', async () => {
    await second.goto('/carte')
    await tid(second, 'banner.membership_card.send').click()
    await expect(second).toHaveURL(/\/compte/)
    await expect(tid(second, 'account.card.status')).toContainText('Nouvelle carte demandée : Carte expirée')
    cardsBefore = storedCards()
    await tid(second, 'account.card.input').setInputFiles(cardFile('membership_card_2.jpg'))
    await expect(tid(second, 'account.card.preview')).toBeVisible()
    await tid(second, 'account.card.send').click()
    await expect(tid(second, 'confirm.dialog')).toContainText('Votre nouvelle carte sera vérifiée par un administrateur. L’ancienne sera effacée. Votre compte reste actif.')
    await tid(second, 'confirm.ok').click()
    await expect(tid(second, 'account.card.status')).toContainText(/Envoyée le \d{2}\/\d{2}\/\d{4}, en attente de vérification/)
    await expect(tid(second, 'banner.membership_card')).toHaveCount(0)
    await tid(second, 'account.card.view').click()
    await expect(tid(second, 'account.card.viewer')).toBeVisible()
    await expectRendered(second, 'account.card.viewer.image')
    await second.keyboard.press('Escape')
    const cardsAfter = storedCards()
    if (cardsBefore && cardsAfter) expect(cardsAfter).toHaveLength(cardsBefore.length)
    const summary = await call('/admin/summary', await adminToken())
    expect(summary.json.membership_cards_to_review).toBe(1)
    await second.screenshot({ path: join(runDir, 'web', 'P51.19-user.png') })
  })

  await step('P51.20', '(test) Carte inaccessible aux observateurs, coordinateurs, administrateurs sans 2FA et anonymes', async () => {
    const path = `/admin/users/${OBS.card}/membership-card`
    const alice = await call(path, await token('obs_alice'))
    expect([alice.status, alice.code]).toEqual([403, 'forbidden'])
    const chloe = await call(path, await token('coord_chloe'))
    expect([chloe.status, chloe.code]).toEqual([403, 'forbidden'])
    const noMfa = await call(path, await token('admin_sans2fa'))
    expect([noMfa.status, noMfa.code]).toEqual([403, 'mfa_enrolment_required'])
    expect((await call(path, null)).status).toBe(401)
    for (const bad of [alice, chloe, noMfa]) expect(isJpeg(bad.body)).toBe(false)
    for (const action of ['verify', 'request']) {
      const res = await call(`/admin/users/${OBS.active}/membership-card/${action}`, await token('obs_alice'), { method: 'POST', body: JSON.stringify({ reason: 'expired' }) })
      expect([res.status, res.code]).toEqual([403, 'forbidden'])
    }
    const alicesOwn = await call('/me/membership-card', await token('obs_alice'))
    expect(alicesOwn.status).toBe(404)
    const noPut = await putCard(await token('obs_alice'), cardBytes('membership_card.jpg'))
    expect([noPut.status, noPut.code]).toEqual([409, 'membership_card_not_expected'])
  })

  await step('P51.21', '(test) Export RGPD sans octets, exports et snapshot réservés aux membres sans trace de carte', async () => {
    const bearer = await token('obs_carte_expiree')
    const exported = await call('/me/export', bearer)
    expect(exported.status).toBe(200)
    expect(exported.json.membership_card_url).toMatch(/\/me\/membership-card$/)
    expect(exported.body.length).toBeLessThan(100_000)
    expect(exported.body.toString('latin1')).not.toContain('/9j/')
    expect(exported.body.includes(Buffer.from([0xff, 0xd8, 0xff]))).toBe(false)
    const own = await call('/me/membership-card', bearer)
    expect(own.status).toBe(200)
    expect(own.headers.get('cache-control')).toContain('no-store')
    expect(own.headers.get('x-content-type-options')).toBe('nosniff')
    expect(own.headers.get('content-disposition')).toMatch(/^inline/)
    expect(hasExif(own.body)).toBe(false)

    const trace = /membership|carte[_ -]?d.?adh|adh[ée]rent|EX-0000|Camille|obs_carte|\/9j\//i
    const exporter = await token('admin_sans2fa')
    for (const path of ['/exports/observations.csv', '/exports/observations.geojson', '/exports/nests.csv']) {
      expect((await call(path, null)).status, path).toBe(401)
      const refused = await call(path, bearer)
      expect([refused.status, refused.code], path).toEqual([403, 'grade_insufficient'])
      const res = await call(path, exporter)
      expect(res.status, path).toBe(200)
      expect(res.body.toString('utf8'), path).not.toMatch(trace)
    }
    const origin = new URL(api).origin
    const member = { headers: { authorization: `Bearer ${bearer}` } }
    expect((await fetch(`${origin}/snapshot/manifest.json`)).status).toBe(401)
    const manifestRes = await fetch(`${origin}/snapshot/manifest.json`, member)
    expect(manifestRes.status).toBe(200)
    const manifestText = await manifestRes.text()
    expect(manifestText).not.toMatch(trace)
    const manifest = JSON.parse(manifestText)
    const files: string[] = (manifest.files ?? []).map((f: string | { name: string }) => (typeof f === 'string' ? f : f.name))
    expect(files.length).toBeGreaterThan(0)
    for (const name of files) {
      const res = await fetch(`${origin}/snapshot/${name}`, member)
      expect(res.status, name).toBe(200)
      expect(Buffer.from(await res.arrayBuffer()).toString('latin1'), name).not.toMatch(/membership|EX-0000|Camille|obs_carte/i)
    }
    const profile = await call(`/users/${OBS.card}`, await token('obs_alice'))
    expect(JSON.stringify(profile.json ?? {})).not.toMatch(/membership|card/i)
    const sync = await call('/sync/pull?since=0', await token('obs_carte_expiree'))
    expect(sync.body.toString('utf8')).not.toMatch(/membership/i)
  })

  await step('P51.22', '(test) Effacement immédiat du compte : le fichier de la carte est supprimé', async () => {
    const before = storedCards()
    const bearer = await token('obs_carte_expiree')
    const res = await call('/me', bearer, { method: 'DELETE', body: JSON.stringify({ password, observations: 'anonymise', immediate: true }) })
    expect(res.status).toBe(204)
    const gone = await call(`/admin/users/${OBS.expired}`, await adminToken())
    expect(gone.status).toBe(404)
    const card = await call(`/admin/users/${OBS.expired}/membership-card`, await adminToken())
    expect(card.status).toBe(404)
    const after = storedCards()
    if (before && after) {
      expect(after).toHaveLength(before.length - 1)
      expect(after.every((f) => before.includes(f))).toBe(true)
    }
    const login = await call('/auth/login', null, { method: 'POST', body: JSON.stringify({ login: 'obs_carte_expiree', password }) })
    expect(login.status).toBe(401)
  })

  await step('P51.23', '(390) File des validations et visionneuse sur téléphone', async () => {
    await admin.setViewportSize({ width: 390, height: 844 })
    await admin.goto('/admin/validations')
    await expect(tid(admin, 'admin.approvals.screen')).toBeVisible()
    await expect(tid(admin, `admin.approvals.card.${OBS.asked}`)).toBeVisible()
    await tid(admin, `admin.approvals.more.${OBS.asked}`).click()
    await tid(admin, `admin.approvals.view_card.${OBS.asked}`).click()
    const dialog = tid(admin, 'admin.card_viewer.dialog')
    await expect(dialog).toBeVisible()
    await expectRendered(admin, 'admin.card_viewer.image')
    await expect.poll(async () => {
      const b = (await dialog.boundingBox())!
      return [b.x, b.y, b.width, b.height].map(Math.round)
    }).toEqual([0, 0, 390, 844])
    for (const id of ['admin.card_viewer.request', 'admin.card_viewer.reject', 'admin.card_viewer.close', 'admin.card_viewer.rotate']) {
      const b = await tid(admin, id).boundingBox()
      expect(b, id).not.toBeNull()
      expect(b!.x).toBeGreaterThanOrEqual(0)
      expect(b!.x + b!.width).toBeLessThanOrEqual(390)
      expect(b!.y + b!.height).toBeLessThanOrEqual(844)
    }
    await admin.setViewportSize({ width: 1440, height: 900 })
  })

  const pseudo2 = `qa_carte2_${runTag}`
  const third = await userContext.newPage()
  let id2 = ''
  await step('P51.24', 'Inscription : envoi coupé puis « Réessayer » depuis l’écran des codes', async () => {
    await third.goto('/inscription')
    await fillIdentity(third, pseudo2)
    await tid(third, 'auth.register.pseudonym').fill(pseudo2)
    await tid(third, 'auth.register.password').fill(password)
    await tid(third, 'auth.register.consent').check()
    await tid(third, 'auth.register.rules').check()
    await tid(third, 'auth.register.card.input').setInputFiles(cardFile('membership_card.jpg'))
    await expect(tid(third, 'auth.register.card.preview')).toBeVisible()
    await third.route('**/api/v1/me/membership-card', async (route) => {
      if (route.request().method() !== 'PUT') return route.continue()
      await route.fulfill({ status: 503, contentType: 'application/problem+json', headers: cors(route), body: JSON.stringify({ type: 'about:blank', title: 'Indisponible', status: 503, code: 'unavailable' }) })
    })
    await tid(third, 'auth.register.submit').click()
    await expect(tid(third, 'auth.recovery_codes.card_retry')).toBeVisible()
    await third.unroute('**/api/v1/me/membership-card')
    await tid(third, 'auth.recovery_codes.card_retry').click()
    await expect(tid(third, 'auth.recovery_codes.card_status')).toHaveText('Carte d’adhérent envoyée.')
    await expect(tid(third, 'auth.recovery_codes.card_retry')).toHaveCount(0)
    const me = await call('/me', await token(pseudo2))
    expect(me.json.membership_card.state).toBe('submitted')
    id2 = me.json.id
    await tid(third, 'auth.recovery_codes.confirm').check()
    await tid(third, 'auth.recovery_codes.continue').click()
    await expect(tid(third, 'gate.pending.card.status')).toContainText('Carte d’adhérent envoyée le')
  })

  await step('P51.25', '(test) Dixième envoi par heure : 429 ; demande d’effacement différé : carte conservée, lecture 403, annulation', async () => {
    const bearer = await token(pseudo2)
    let limited: Awaited<ReturnType<typeof putCard>> | null = null
    let accepted = 0
    for (let i = 0; i < 12 && !limited; i++) {
      const res = await putCard(bearer, cardBytes(i % 2 ? 'membership_card.jpg' : 'membership_card_2.jpg'))
      if (res.status === 429) limited = res
      else {
        expect(res.status).toBe(200)
        accepted++
      }
    }
    expect(limited, 'aucun 429 après 12 envois').not.toBeNull()
    expect(limited!.code).toBe('rate_limited')
    expect(accepted + 1).toBeLessThanOrEqual(10)
    const before = storedCards()
    const grace = await call('/me', bearer, { method: 'DELETE', body: JSON.stringify({ password, observations: 'anonymise' }) })
    expect(grace.status).toBe(202)
    const locked = await call('/me/membership-card', await token(pseudo2))
    expect([locked.status, locked.code]).toEqual([403, 'account_deletion_pending'])
    expect(storedCards()).toHaveLength(before!.length)
    const kept = await call(`/admin/users/${id2}/membership-card`, await adminToken())
    expect(kept.status).toBe(200)
    const cancel = await call('/me/deletion/cancel', await token(pseudo2), { method: 'POST' })
    expect(cancel.status).toBe(200)
    const again = await call('/me/membership-card', await token(pseudo2))
    expect(again.status).toBe(200)
  })

  await step('P51.26', 'Carte redemandée sur un compte en attente : nouvel envoi, puis « Valider » redevient possible', async () => {
    await loginUi(third, 'obs_carte_demandee')
    await expect(tid(third, 'gate.pending')).toBeVisible()
    await expect(tid(third, 'gate.pending.card.status')).toContainText('Un administrateur demande une nouvelle carte d’adhérent : Carte non valide (autre association ou autre document).')
    await expect(tid(third, 'gate.pending.card.pick')).toHaveText(/Envoyer une nouvelle carte/)
    await tid(third, 'gate.pending.card.input').setInputFiles(cardFile('membership_card_2.jpg'))
    await tid(third, 'gate.pending.card.send').click()
    await expect(tid(third, 'gate.pending.card.status')).toContainText(/Carte d’adhérent envoyée le \d{2}\/\d{2}\/\d{4}\. Un administrateur va la vérifier\./)
    const me = await call('/me', await token('obs_carte_demandee'))
    expect(me.json.membership_card).toMatchObject({ state: 'submitted', resubmit_reason: null })
    await admin.goto('/admin/validations')
    await expect(tid(admin, `admin.approvals.card.${OBS.asked}`)).toHaveText('Carte à vérifier')
    await expect(tid(admin, `admin.approvals.approve.${OBS.asked}`)).toBeEnabled()
    await tid(admin, `admin.approvals.grade.${OBS.asked}`).selectOption('confirmed_observer')
    await tid(admin, `admin.approvals.approve.${OBS.asked}`).click()
    await expect(tid(admin, `admin.approvals.row.${OBS.asked}`)).toHaveCount(0)
    const record = await call(`/admin/users/${OBS.asked}`, await adminToken())
    expect(record.json.status).toBe('active')
    expect(record.json.role).toBe('confirmed_observer')
    expect(record.json.membership_card.state).toBe('verified')
    await third.reload()
    await expect(tid(third, 'ws.map')).toBeVisible()
  })

  await step('P51.27', 'Effacement d’un compte refusé par un administrateur : le fichier de la carte disparaît', async () => {
    const before = storedCards()!
    await admin.goto(`/admin/utilisateurs/${qaId}`)
    await expect(tid(admin, 'admin.user.card')).toContainText('Carte reçue le')
    await tid(admin, 'admin.user.erase').click()
    await tid(admin, 'admin.confirm.typed').fill(pseudo)
    await tid(admin, 'admin.confirm').click()
    await expect.poll(async () => (await call(`/admin/users/${qaId}`, await adminToken())).status).toBe(404)
    await expect.poll(() => storedCards()!.length, { message: 'fichier de carte supprimé après la suppression du compte' }).toBe(before.length - 1)
    expect((await call(`/admin/users/${qaId}/membership-card`, await adminToken())).status).toBe(404)
  })

  await userContext.close()
})

mockTest('P51 Carte d’adhérent LPO, cas simulés @web-mock', async ({ page, mock, step }) => {
  const reasonsTable: [number, string, RegExp][] = [
    [413, 'payload_too_large', /Image trop lourde \(1,5 Mo au plus\)\. Recadrez la carte ou choisissez une autre photo\./],
    [422, 'media_unsupported_format', /Image refusée : choisissez une autre photo de votre carte\./],
    [409, 'membership_card_not_expected', /Votre compte n’attend pas de carte d’adhérent\./],
    [429, 'rate_limited', /Trop d’envois rapprochés\. Réessayez dans quelques minutes\./],
    [507, 'storage_full', /Le serveur est plein\. Réessayez plus tard ou prévenez l’association\./]
  ]
  const waiting = mock.state.users.find((u: { key: string }) => u.key === 'attente')

  await step('P51.28', 'Messages d’erreur d’envoi sur l’écran d’attente, un par code', async () => {
    await signIn(page, 'obs_attente')
    await mockExpect(T(page, 'gate.pending')).toBeVisible()
    for (const [status, code, text] of reasonsTable) {
      await page.route('**/api/v1/me/membership-card', async (route) => {
        if (route.request().method() !== 'PUT') return route.fallback()
        await route.fulfill({ status, contentType: 'application/problem+json', body: JSON.stringify({ type: 'about:blank', title: code, status, code }) })
      })
      await T(page, 'gate.pending.card.input').setInputFiles(cardFile('membership_card.jpg'))
      await T(page, 'gate.pending.card.send').click()
      await mockExpect(T(page, 'gate.pending.card.error'), code).toHaveText(text)
      await mockExpect(T(page, 'gate.pending.card.retry')).toBeVisible()
      await page.unroute('**/api/v1/me/membership-card')
      await page.reload()
      await mockExpect(T(page, 'gate.pending')).toBeVisible()
    }
  })

  await step('P51.29', 'Limite de dix envois par heure du serveur simulé : message de l’écran d’attente', async () => {
    const stamp = BASE_NOW + mock.state.clock * 1000
    waiting.card.uploads = Array.from({ length: 10 }, () => stamp)
    await T(page, 'gate.pending.card.input').setInputFiles(cardFile('membership_card.jpg'))
    await T(page, 'gate.pending.card.send').click()
    await mockExpect(T(page, 'gate.pending.card.error')).toHaveText('Trop d’envois rapprochés. Réessayez dans quelques minutes.')
    mockExpect(waiting.card.state).toBe('missing')
  })

  await step('P51.30', 'Option désactivée : aucune étape carte à l’inscription ni sur l’écran d’attente', async () => {
    mock.state.membershipCardRequired = false
    await page.context().clearCookies()
    await page.goto('/inscription')
    await mockExpect(T(page, 'auth.register.screen')).toBeVisible()
    await mockExpect(T(page, 'auth.register.card')).toHaveCount(0)
    await fillIdentity(page, 'qa_sans_carte')
    await T(page, 'auth.register.pseudonym').fill('qa_sans_carte')
    await T(page, 'auth.register.password').fill(PASSWORD)
    await T(page, 'auth.register.consent').check()
    await T(page, 'auth.register.rules').check()
    await mockExpect(T(page, 'auth.register.submit')).toBeEnabled()
    await mockExpect(T(page, 'auth.register.submit.hint')).toHaveCount(0)
    await T(page, 'auth.register.submit').click()
    await mockExpect(T(page, 'auth.recovery_codes.screen')).toBeVisible()
    await mockExpect(T(page, 'auth.recovery_codes.card_status')).toHaveCount(0)
    await T(page, 'auth.recovery_codes.confirm').check()
    await T(page, 'auth.recovery_codes.continue').click()
    await mockExpect(T(page, 'gate.pending')).toBeVisible()
    await mockExpect(T(page, 'gate.pending.card.status')).toHaveCount(0)
  })

  await step('P51.31', 'Bandeau « Plus tard » : masqué pendant la session, de retour au rechargement', async () => {
    mock.state.membershipCardRequired = true
    const louise = mock.state.users.find((u: { key: string }) => u.key === 'louise')
    mockExpect(louise.card).toMatchObject({ state: 'requested', resubmit_reason: 'unreadable' })
    await T(page, 'topbar.account').click()
    await T(page, 'account.logout').click()
    await mockExpect(T(page, 'auth.login.screen')).toBeVisible()
    await signIn(page, 'obs_louise')
    await mockExpect(T(page, 'banner.membership_card')).toContainText('Un administrateur demande une nouvelle carte d’adhérent : Carte illisible (floue, coupée ou avec un reflet).')
    await T(page, 'banner.membership_card.later').click()
    await mockExpect(T(page, 'banner.membership_card')).toHaveCount(0)
    await T(page, 'sidebar.item.nests').click()
    await mockExpect(T(page, 'ws.table')).toBeVisible()
    await mockExpect(T(page, 'banner.membership_card')).toHaveCount(0)
    await page.reload()
    await mockExpect(T(page, 'banner.membership_card')).toBeVisible()
  })
})
