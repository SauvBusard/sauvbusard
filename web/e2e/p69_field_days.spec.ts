import type { Locator, Page } from '@playwright/test'
import { test as realTest, expect } from './support/step'
import { test as mockTest, signIn, TOTP } from './support/mock'
import { download, readText, tid } from './support/web'
import { apiUrl, ids, password } from './support/seed'
import { freshTotp, login } from './support/real'

const api = `${apiUrl}/api/v1`
const DAY = '2026-06-15'
const DAY_FR = '15/06/2026'
const ESTIMATE_DAY_FR = '07/06/2026'

type Step = (id: string, title: string, fn?: () => Promise<void>) => Promise<void>

async function token(pseudonym: string, withCode = false): Promise<string> {
  const post = async (path: string, body: unknown) => {
    const res = await fetch(`${api}${path}`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) })
    if (!res.ok) throw new Error(`POST ${path} pour ${pseudonym} : ${res.status} ${await res.text()}`)
    return res.json()
  }
  const first = await post('/auth/login', { login: pseudonym, password })
  if (!withCode) return first.access_token
  return (await post('/auth/login/mfa', { mfa_token: first.mfa_token, code: await freshTotp() })).access_token
}

const call = (path: string, bearer: string, init: RequestInit = {}) =>
  fetch(`${api}${path}`, { ...init, headers: { authorization: `Bearer ${bearer}`, 'content-type': 'application/json', ...(init.headers ?? {}) } })

async function typeInto(field: Locator, text: string) {
  await field.click()
  await field.press('Control+a')
  await field.pressSequentially(text)
}

async function pickMode(page: Page, mode: string) {
  await tid(page, `fieldday.form.mode.option.${mode}`).locator('xpath=ancestor::label').click()
}

async function openForm(page: Page) {
  await tid(page, 'fieldday.add').click()
  await expect(tid(page, 'fieldday.form.screen')).toBeVisible()
}

async function aliceFlow(page: Page, step: Step, opts: { commune: string; dayId: () => Promise<string> }) {
  await step('P69.01', 'Compte › Profil : commune de départ « Toul », statut bénévole en lecture seule', async () => {
    await page.goto('/compte')
    await expect(tid(page, 'fieldday.commune.current')).toContainText('aucune')
    await tid(page, 'fieldday.commune.input').click()
    await tid(page, 'fieldday.commune.input').pressSequentially(opts.commune)
    await expect(tid(page, 'fieldday.commune.option.54528')).toBeVisible()
    await tid(page, 'fieldday.commune.option.54528').click()
    await expect(tid(page, 'fieldday.commune.current')).toContainText('Toul')
    await expect(tid(page, 'fieldday.commune.staff')).toContainText('bénévole')
    await expect(tid(page, 'fieldday.commune.clear')).toBeEnabled()
  })

  await step('P69.02', 'Mes journées : liste vide, pas d’accès à l’effort de terrain', async () => {
    await tid(page, 'sidebar.item.field_days').click()
    await expect(tid(page, 'fieldday.list.screen')).toBeVisible()
    await expect(tid(page, 'fieldday.empty')).toBeVisible()
    await expect(tid(page, 'sidebar.item.field_effort')).toHaveCount(0)
    await expect(tid(page, 'fieldday.export_csv')).toBeDisabled()
  })

  await step('P69.03', 'Nouvelle journée : estimation d’un jour avec saisies, aucune estimation un jour sans saisie', async () => {
    await openForm(page)
    await typeInto(tid(page, 'fieldday.form.day'), ESTIMATE_DAY_FR)
    await expect(tid(page, 'fieldday.form.estimate')).toHaveText(/^Estimation : \d+ km — Corrigez avec votre compteur$/)
    const km = Number((await tid(page, 'fieldday.form.estimate').innerText()).match(/(\d+) km/)![1])
    expect(km).toBeGreaterThan(0)
    await tid(page, 'fieldday.form.use_estimate').click()
    await expect(tid(page, 'fieldday.form.km')).toHaveValue(String(km))
    await typeInto(tid(page, 'fieldday.form.day'), DAY_FR)
    await expect(tid(page, 'fieldday.form.estimate')).toContainText('Aucune saisie ce jour')
    await expect(tid(page, 'fieldday.form.use_estimate')).toHaveCount(0)
  })

  await step('P69.04', 'Enregistrer 52 km, 4,5 h, covoiturage puis voiture, motif : ligne et totaux de saison', async () => {
    await typeInto(tid(page, 'fieldday.form.km'), '52')
    await typeInto(tid(page, 'fieldday.form.duration'), '4,5')
    await pickMode(page, 'carpool_passenger')
    await expect(tid(page, 'fieldday.form.passenger_help')).toContainText('Les kilomètres d’un passager ne comptent pas')
    await pickMode(page, 'car')
    await expect(tid(page, 'fieldday.form.passenger_help')).toHaveCount(0)
    await tid(page, 'fieldday.form.sector').selectOption({ index: 0 })
    await tid(page, 'fieldday.form.notes').pressSequentially('Prospection fictive autour de Toul')
    await tid(page, 'fieldday.form.save').click()
    await expect(tid(page, 'fieldday.form.screen')).toBeHidden()
    await expect(tid(page, `fieldday.row.${DAY}`)).toContainText('52 km')
    await expect(tid(page, `fieldday.row.${DAY}`)).toContainText('4,5')
    await expect(tid(page, 'fieldday.season.2026')).toHaveText('2026 : 1 journée · 52 km · 4,5 h')
  })

  await step('P69.05', 'Modifier : 60 km, totaux mis à jour', async () => {
    await tid(page, `fieldday.row.${DAY}`).getByRole('button').click()
    await expect(tid(page, 'fieldday.form.km')).toHaveValue('52')
    await typeInto(tid(page, 'fieldday.form.km'), '60')
    await tid(page, 'fieldday.form.save').click()
    await expect(tid(page, 'fieldday.form.screen')).toBeHidden()
    await expect(tid(page, 'fieldday.season.2026')).toHaveText('2026 : 1 journée · 60 km · 4,5 h')
  })

  await step('P69.06', 'Même date : « Vous avez déjà une journée le 15/06/2026. »', async () => {
    await openForm(page)
    await typeInto(tid(page, 'fieldday.form.day'), DAY_FR)
    await typeInto(tid(page, 'fieldday.form.km'), '10')
    await tid(page, 'fieldday.form.save').click()
    await expect(tid(page, 'fieldday.form.error')).toHaveText(`Vous avez déjà une journée le ${DAY_FR}.`)
    await page.keyboard.press('Escape')
    await expect(tid(page, 'fieldday.form.screen')).toBeHidden()
  })

  await step('P69.07', 'Export CSV : fichier avec en-tête et ma ligne', async () => {
    const file = await download(page, () => tid(page, 'fieldday.export_csv').click())
    expect(file.name).toMatch(/^sauvbusard_journees-terrain_mes-journees_\d{4}-\d{2}-\d{2}\.csv$/)
    const lines = readText(file.path).replace(/^\uFEFF/, '').split(/\r?\n/).filter(Boolean)
    expect(lines[0]).toBe('day,pseudonym,status,sector,mode,km,counted_km,hours,notes')
    expect(lines).toHaveLength(2)
    expect(lines[1]).toContain(`${DAY},obs_alice,benevole`)
    expect(lines[1]).toContain(',car,60,60,')
  })

  await step('P69.08', 'Supprimer : liste vide, corbeille, restauration', async () => {
    const id = await opts.dayId()
    await tid(page, `fieldday.row.${DAY}`).getByRole('button').click()
    await tid(page, 'fieldday.form.delete').click()
    await expect(tid(page, 'fieldday.form.screen')).toBeHidden()
    await expect(tid(page, 'fieldday.empty')).toBeVisible()
    await page.goto('/corbeille')
    await expect(tid(page, `trash.row.${id}`)).toContainText('Journée de terrain')
    await tid(page, `trash.restore.${id}`).click()
    await expect(tid(page, `trash.row.${id}`)).toHaveCount(0)
    await page.goto('/journees')
    await expect(tid(page, `fieldday.row.${DAY}`)).toContainText('60 km')
  })

  await step('P69.09', 'Effacer la commune de départ', async () => {
    await page.goto('/compte')
    await tid(page, 'fieldday.commune.clear').click()
    await expect(tid(page, 'fieldday.commune.current')).toContainText('aucune')
    await expect(tid(page, 'fieldday.commune.clear')).toBeDisabled()
    await tid(page, 'fieldday.commune.input').click()
    await tid(page, 'fieldday.commune.input').pressSequentially(opts.commune)
    await tid(page, 'fieldday.commune.option.54528').click()
    await expect(tid(page, 'fieldday.commune.current')).toContainText('Toul')
  })
}

realTest('P69 Journées de terrain sur le serveur réel @web', async ({ page, browser, step }) => {
  realTest.setTimeout(300_000)
  await login(page, 'obs_alice')
  await expect(tid(page, 'topbar.account')).toBeVisible()

  await aliceFlow(page, step, {
    commune: 'Toul',
    dayId: async () => {
      const res = await call('/field-days?mine=true', await token('obs_alice'))
      return (await res.json()).items.find((d: { day: string }) => d.day === DAY).id
    }
  })

  await step('P69.10', 'Observateur : les journées d’autrui restent invisibles', async () => {
    const aliceToken = await token('obs_alice')
    const res = await call(`/field-days?author_id=${ids.USER_BRUNO}`, aliceToken)
    expect(res.status).toBe(200)
    expect((await res.json()).items).toEqual([])
    expect((await call('/stats/field-days', aliceToken)).status).toBe(403)
    expect((await call(`/field-days/${ids.FIELD_DAY_BRUNO_1}`, aliceToken)).status).toBe(404)
    await page.goto(`/effort`)
    await expect(page.getByRole('heading', { name: 'Accès réservé', exact: true })).toBeVisible()
  })

  const chloe = await (await browser.newContext({ locale: 'fr-FR', timezoneId: 'Europe/Paris', viewport: { width: 1440, height: 900 }, acceptDownloads: true })).newPage()
  await step('P69.11', 'Coordinatrice : effort du secteur Nord, 2026 : 3 journées, 95 km, 12 h, 2 bénévoles', async () => {
    await login(chloe, 'coord_chloe')
    await expect(tid(chloe, 'topbar.account')).toBeVisible()
    await tid(chloe, 'sidebar.item.field_effort').click()
    await expect(tid(chloe, 'fieldday.effort.screen')).toBeVisible()
    const row = tid(chloe, `fieldday.effort.row.2026.${ids.SECTOR_NORD}`)
    await expect(row).toBeVisible()
    const cells = row.locator('td')
    await expect(cells.nth(1)).toHaveText('3')
    await expect(cells.nth(2)).toHaveText('95')
    await expect(cells.nth(3)).toHaveText('12')
    await expect(cells.nth(4)).toHaveText('1,5')
    await expect(cells.nth(5)).toHaveText('2')
    await expect(cells.nth(6)).toHaveText('0')
    await expect(tid(chloe, 'fieldday.effort.totals')).toContainText('95')
    await expect(tid(chloe, `fieldday.row.${ids.FIELD_DAY_BRUNO_1}`)).toContainText('obs_bruno')
    await expect(tid(chloe, `fieldday.row.${ids.FIELD_DAY_BRUNO_2}`)).toContainText('0 km compté sur 40')
    await expect(tid(chloe, `fieldday.row.${ids.FIELD_DAY_DAN_1}`)).toHaveCount(0)
  })

  await step('P69.12', 'Coordinatrice : corriger les kilomètres d’un bénévole de son secteur (85)', async () => {
    await tid(chloe, `fieldday.row.${ids.FIELD_DAY_BRUNO_1}`).getByRole('button').click()
    await expect(tid(chloe, 'fieldday.form.estimate')).toHaveCount(0)
    await typeInto(tid(chloe, 'fieldday.form.km'), '85')
    await tid(chloe, 'fieldday.form.save').click()
    await expect(tid(chloe, 'fieldday.form.screen')).toBeHidden()
    await expect(tid(chloe, `fieldday.effort.row.2026.${ids.SECTOR_NORD}`).locator('td').nth(2)).toHaveText('100')
    const record = await (await call(`/field-days/${ids.FIELD_DAY_BRUNO_1}`, await token('coord_chloe'))).json()
    expect(record).toMatchObject({ km: 85, author_id: ids.USER_BRUNO, updated_by: ids.USER_CHLOE })
  })

  const admin = await (await browser.newContext({ locale: 'fr-FR', timezoneId: 'Europe/Paris', viewport: { width: 1440, height: 900 }, acceptDownloads: true })).newPage()
  await step('P69.13', 'Administrateur (2FA) : toutes les journées, ligne « sans secteur » avec 1 salarié', async () => {
    await login(admin, 'admin_dan', { code: await freshTotp() })
    await expect(tid(admin, 'topbar.account')).toBeVisible()
    await admin.goto('/effort')
    await expect(tid(admin, 'fieldday.effort.screen')).toBeVisible()
    const none = tid(admin, 'fieldday.effort.row.2026.none')
    await expect(none).toBeVisible()
    await expect(none.locator('td').nth(1)).toHaveText('2')
    await expect(none.locator('td').nth(6)).toHaveText('1')
    await expect(tid(admin, `fieldday.effort.row.2026.${ids.SECTOR_NORD}`)).toBeVisible()
    await expect(tid(admin, `fieldday.row.${ids.FIELD_DAY_DAN_1}`)).toContainText('Salarié(e)')
    await tid(admin, 'fieldday.effort.year').selectOption('2026')
    await expect(tid(admin, 'fieldday.effort.totals')).toBeVisible()
  })

  await step('P69.14', 'Administrateur : bascule « Salarié(e) de l’association » dans la fiche d’obs_bruno', async () => {
    await admin.goto(`/admin/utilisateurs/${ids.USER_BRUNO}`)
    const toggle = tid(admin, 'admin.user.staff.toggle')
    await expect(toggle).toHaveAttribute('aria-checked', 'false')
    await toggle.click()
    await expect(toggle).toHaveAttribute('aria-checked', 'true')
    const adminToken = await token('admin_dan', true)
    expect((await (await call(`/admin/users/${ids.USER_BRUNO}`, adminToken)).json()).staff).toBe(true)
    await toggle.click()
    await expect(toggle).toHaveAttribute('aria-checked', 'false')
  })

  await step('P69.15', 'Administrateur : export CSV de l’effort', async () => {
    await admin.goto('/effort')
    await expect(tid(admin, 'fieldday.effort.screen')).toBeVisible()
    const file = await download(admin, () => tid(admin, 'fieldday.effort.export_csv').click())
    expect(file.name).toMatch(/^sauvbusard_journees-terrain_toutes-saisons_\d{4}-\d{2}-\d{2}\.csv$/)
    const lines = readText(file.path).replace(/^\uFEFF/, '').split(/\r?\n/).filter(Boolean)
    expect(lines[0]).toBe('day,pseudonym,status,sector,mode,km,counted_km,hours,notes')
    expect(lines.some((l) => l.includes('admin_dan,salarie'))).toBe(true)
    expect(lines.some((l) => l.includes('obs_bruno,benevole') && l.includes(',85,85,'))).toBe(true)
    expect(lines.some((l) => l.includes('carpool_passenger,40,0,'))).toBe(true)
  })

  await step('P69.16', 'Confidentialité : le traitement des journées de terrain est décrit', async () => {
    await page.goto('/confidentialite')
    await expect(page.getByRole('heading', { name: 'Effort de terrain et valorisation du bénévolat' })).toBeVisible()
    await expect(page.getByText('jamais une adresse').first()).toBeVisible()
  })
})

mockTest('P69 Journées de terrain dans le navigateur @web-mock', async ({ page, mock, step }) => {
  mockTest.setTimeout(240_000)
  const alice = mock.state.users.find((u: { key: string }) => u.key === 'alice')
  const sample = mock.state.observations.find((o: { author_id: string }) => o.author_id === alice.id)
  mock.state.observations.push({ ...sample, id: '019b0000-64ff-7000-8000-000000000001', observed_at: '2026-06-07T10:05:00Z', lat: 48.6702, lon: 5.8688, deleted_at: null })
  await signIn(page, 'obs_alice')
  await aliceFlow(page, step, {
    commune: 'Toul',
    dayId: async () => mock.state.fieldDays.find((d: { day: string }) => d.day === DAY).id
  })

  await step('P69.20', 'Un 412 ouvre la boîte de conflit, « Garder ma version » enregistre', async () => {
    await page.goto('/journees')
    await tid(page, `fieldday.row.${DAY}`).getByRole('button').click()
    await expect(tid(page, 'fieldday.form.screen')).toBeVisible()
    const day = mock.state.fieldDays.find((d: { day: string }) => d.day === DAY)
    day.km = 33
    day.updated_at = new Date(Date.now() + 5000).toISOString()
    await typeInto(tid(page, 'fieldday.form.km'), '70')
    await tid(page, 'fieldday.form.save').click()
    await expect(tid(page, 'conflict.dialog')).toBeVisible()
    await tid(page, 'conflict.keep_mine').click()
    await expect(tid(page, 'fieldday.season.2026')).toContainText('70 km')
  })
})

mockTest('P69 Effort de terrain et statut salarié dans le navigateur @web-mock', async ({ page, mock, step }) => {
  const user = (key: string) => mock.state.users.find((u: { key: string }) => u.key === key)
  const sector = user('chloe').coordinator_sector_ids[0]
  const row = (id: string, author: string, day: string, mode: string, km: number, minutes: number, sectorId: string | null, staff = false) => ({
    id, author_id: user(author).id, day, mode, km, duration_min: minutes, sector_id: sectorId, notes: '', staff, updated_by: user(author).id,
    created_at: `${day}T18:00:00.000Z`, updated_at: `${day}T18:00:00.000Z`, deleted_at: null
  })
  mock.state.fieldDays = [
    row('019b0000-6401-7000-8000-000000000001', 'bruno', '2026-06-10', 'car', 80, 360, sector),
    row('019b0000-6401-7000-8000-000000000002', 'bruno', '2026-06-11', 'carpool_passenger', 40, 240, sector),
    row('019b0000-6401-7000-8000-000000000003', 'chloe', '2026-06-12', 'bike', 15, 120, sector),
    row('019b0000-6401-7000-8000-000000000004', 'dan', '2026-05-20', 'car', 120, 480, null, true)
  ]

  await step('P69.21', 'Coordinatrice : 3 journées, 95 km, 2 bénévoles, pas la journée sans secteur', async () => {
    await signIn(page, 'coord_chloe')
    await tid(page, 'sidebar.item.field_effort').click()
    const cells = tid(page, `fieldday.effort.row.2026.${sector}`).locator('td')
    await expect(cells.nth(1)).toHaveText('3')
    await expect(cells.nth(2)).toHaveText('95')
    await expect(cells.nth(3)).toHaveText('12')
    await expect(cells.nth(5)).toHaveText('2')
    await expect(tid(page, 'fieldday.row.019b0000-6401-7000-8000-000000000004')).toHaveCount(0)
    await tid(page, 'fieldday.row.019b0000-6401-7000-8000-000000000001').getByRole('button').click()
    await typeInto(tid(page, 'fieldday.form.km'), '85')
    await tid(page, 'fieldday.form.save').click()
    await expect(cells.nth(2)).toHaveText('100')
  })

  await step('P69.22', 'Administrateur : ligne sans secteur avec 1 salarié, bascule du statut dans la fiche', async () => {
    await tid(page, 'topbar.account').click()
    await tid(page, 'account.logout').click()
    await signIn(page, 'admin_dan', { code: TOTP })
    await page.goto('/effort')
    const none = tid(page, 'fieldday.effort.row.2026.none')
    await expect(none.locator('td').nth(6)).toHaveText('1')
    await page.goto(`/admin/utilisateurs/${user('bruno').id}`)
    const toggle = tid(page, 'admin.user.staff.toggle')
    await expect(toggle).toHaveAttribute('aria-checked', 'false')
    await toggle.click()
    await expect(toggle).toHaveAttribute('aria-checked', 'true')
    expect(user('bruno').staff).toBe(true)
  })

  await step('P69.23', 'Manageuse de données sans secteur : effort de tous les secteurs, journées d’autrui', async () => {
    await tid(page, 'topbar.account').click()
    await tid(page, 'account.logout').click()
    await signIn(page, 'gest_emma', { code: TOTP })
    await tid(page, 'sidebar.item.field_effort').click()
    await expect(tid(page, `fieldday.effort.row.2026.${sector}`)).toBeVisible()
    await expect(tid(page, 'fieldday.effort.row.2026.none')).toBeVisible()
    await expect(tid(page, 'fieldday.row.019b0000-6401-7000-8000-000000000004')).toBeVisible()
  })
})
