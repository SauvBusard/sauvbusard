import { readFileSync } from 'node:fs'
import { inflateRawSync } from 'node:zlib'
import type { Page } from '@playwright/test'
import { test, expect } from './support/step'
import { test as mockTest, expect as mockExpect, T, TOTP, signIn } from './support/mock'
import { download, tid } from './support/web'
import { sessionToken } from './support/card'
import { apiUrl, ids, password } from './support/seed'
import { TOTP_SECRET_EMMA, freshTotp, login, logout } from './support/real'

const XLSX = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
const api = `${apiUrl}/api/v1`
const isZip = (path: string) => readFileSync(path).subarray(0, 2).toString('latin1') === 'PK'

function unzip(buf: Buffer): Map<string, Buffer> {
  const end = buf.lastIndexOf(Buffer.from([0x50, 0x4b, 0x05, 0x06]))
  const count = buf.readUInt16LE(end + 10)
  let at = buf.readUInt32LE(end + 16)
  const files = new Map<string, Buffer>()
  for (let i = 0; i < count; i++) {
    const method = buf.readUInt16LE(at + 10)
    const size = buf.readUInt32LE(at + 20)
    const nameLen = buf.readUInt16LE(at + 28)
    const skip = nameLen + buf.readUInt16LE(at + 30) + buf.readUInt16LE(at + 32)
    const name = buf.subarray(at + 46, at + 46 + nameLen).toString('utf8')
    const local = buf.readUInt32LE(at + 42)
    const start = local + 30 + buf.readUInt16LE(local + 26) + buf.readUInt16LE(local + 28)
    const data = buf.subarray(start, start + size)
    files.set(name, method === 8 ? inflateRawSync(data) : data)
    at += 46 + skip
  }
  return files
}

function sheetXml(files: Map<string, Buffer>, name: string): string {
  const wb = files.get('xl/workbook.xml')!.toString('utf8')
  const rels = files.get('xl/_rels/workbook.xml.rels')!.toString('utf8')
  const rid = new RegExp(`<sheet [^>]*name="${name}"[^>]*r:id="([^"]+)"`).exec(wb)![1]
  const target = new RegExp(`<Relationship [^>]*Id="${rid}"[^>]*Target="([^"]+)"`).exec(rels)?.[1]
    ?? new RegExp(`<Relationship [^>]*Target="([^"]+)"[^>]*Id="${rid}"`).exec(rels)![1]
  return files.get(`xl/${target.replace(/^\/?xl\//, '')}`)!.toString('utf8')
}

function cell(xml: string, ref: string): string | undefined {
  const c = new RegExp(`<c r="${ref}"[^>]*?(?:/>|>(.*?)</c>)`).exec(xml)?.[1] ?? ''
  return /<t[^>]*>([^<]*)<\/t>/.exec(c)?.[1] ?? /<v>([^<]*)<\/v>/.exec(c)?.[1]
}

async function mockLogout(page: Page) {
  await T(page, 'topbar.account').click()
  await T(page, 'account.logout').click()
  await mockExpect(T(page, 'auth.login.screen')).toBeVisible()
}

async function exportFrom(page: Page, scope: 'all' | 'sector', season: number, sectorLabel?: string) {
  await T(page, 'national_export.open').click()
  await mockExpect(T(page, 'national_export.dialog')).toBeVisible()
  await T(page, `national_export.scope.${scope}`).check()
  if (scope === 'sector' && sectorLabel) await T(page, 'national_export.sector').selectOption({ label: sectorLabel })
  await T(page, 'national_export.season').fill(String(season))
}

mockTest('P63 Export au format national (Excel), cas simulés @web-mock', async ({ page, mock, step }) => {
  mockTest.setTimeout(180_000)
  await step('P63.01', 'Observateur confirmé : action absente des Nids, Jeux de données réservés aux manageurs', async () => {
    await signIn(page, 'obs_alice')
    await page.goto('/nids')
    await mockExpect(T(page, 'ws')).toBeVisible()
    await mockExpect(T(page, 'national_export.open')).toHaveCount(0)
    await page.goto('/donnees')
    await mockExpect(T(page, 'shell.grade_insufficient')).toBeVisible()
    await mockExpect(T(page, 'national_export.open')).toHaveCount(0)
    mockExpect(mock.callsTo('GET', '/exports/national-template')).toHaveLength(0)
  })

  await step('P63.02', 'Manageur de données : secteur obligatoire, téléchargement nids_2026.xlsx', async () => {
    await mockLogout(page)
    await signIn(page, 'gest_emma', { code: TOTP })
    await page.goto('/donnees')
    await exportFrom(page, 'sector', 2026)
    await T(page, 'national_export.sector').selectOption('')
    await mockExpect(T(page, 'national_export.submit')).toBeDisabled()
    await T(page, 'national_export.sector').selectOption({ index: 1 })
    const response = page.waitForResponse((r) => r.url().includes('/exports/nests.xlsx'))
    const file = await download(page, () => T(page, 'national_export.submit').click())
    mockExpect(file.name).toBe('nids_2026.xlsx')
    mockExpect((await response).headers()['content-type']).toBe(XLSX)
    mockExpect(isZip(file.path)).toBe(true)
    const call = mock.callsTo('GET', '/exports/nests.xlsx').at(-1)!
    mockExpect(call.query.scope).toBe('sector')
    mockExpect(call.query.season).toBe('2026')
    mockExpect(call.query.sector_id).toBeTruthy()
    await mockExpect(T(page, 'national_export.dialog')).toBeHidden()
  })

  await step('P63.03', 'Nids : même action, tous les nids, saison sans nid : message', async () => {
    await page.goto('/nids')
    await exportFrom(page, 'all', 2019)
    await T(page, 'national_export.submit').click()
    await mockExpect(T(page, 'national_export.error')).toHaveText('Aucun nid pour ces critères.')
    mockExpect(mock.callsTo('GET', '/exports/nests.xlsx').at(-1)!.query).toEqual({ scope: 'all', season: '2019' })
  })

  await step('P63.04', 'Sans modèle importé : action désactivée et expliquée', async () => {
    mock.state.nationalTemplates.splice(0)
    await page.goto('/donnees')
    await mockExpect(T(page, 'national_export.missing')).toHaveText('Aucun modèle national importé : demandez à un administrateur.')
    await mockExpect(T(page, 'national_export.open')).toBeDisabled()
  })

  await step('P63.05', 'Administrateur : page Modèle Excel national vide, fichier refusé avant envoi', async () => {
    await mockLogout(page)
    await signIn(page, 'admin_dan', { code: TOTP })
    await page.goto('/admin/modele-national')
    await mockExpect(T(page, 'admin.template.empty')).toBeVisible()
    const input = T(page, 'admin.template.file').locator('input[type=file]')
    await input.setInputFiles({ name: 'modele.xls', mimeType: 'application/vnd.ms-excel', buffer: Buffer.from('PK') })
    await mockExpect(T(page, 'admin.template.error')).toHaveText('Choisissez un fichier Excel .xlsx.')
    await input.setInputFiles({ name: 'gros.xlsx', mimeType: XLSX, buffer: Buffer.alloc(20 * 1024 * 1024 + 1, 0x50) })
    await mockExpect(T(page, 'admin.template.error')).toHaveText('Fichier trop lourd : 20 Mo au plus.')
    mockExpect(mock.callsTo('PUT', '/admin/national-template')).toHaveLength(0)
  })

  await step('P63.06', 'Classeur incomplet : feuilles manquantes affichées ; 413 et 507 expliqués', async () => {
    const input = T(page, 'admin.template.file').locator('input[type=file]')
    await input.setInputFiles({ name: 'autre.xlsx', mimeType: XLSX, buffer: Buffer.from('pas un classeur') })
    await mockExpect(T(page, 'admin.template.error')).toContainText('Ce fichier n’est pas le classeur national attendu.')
    await mockExpect(T(page, 'admin.template.error')).toContainText('fiche_nid_N1 à fiche_nid_N30')
    await page.route('**/api/v1/admin/national-template', (route) =>
      route.request().method() === 'PUT'
        ? route.fulfill({ status: 413, contentType: 'application/problem+json', body: JSON.stringify({ type: 'about:blank', title: 'Trop gros', status: 413, code: 'payload_too_large' }) })
        : route.fallback()
    , { times: 1 })
    await input.setInputFiles({ name: 'modele.xlsx', mimeType: XLSX, buffer: Buffer.from('PK\u0003\u0004') })
    await mockExpect(T(page, 'admin.template.error')).toHaveText('Fichier trop lourd : 20 Mo au plus.')
    await page.route('**/api/v1/admin/national-template', (route) =>
      route.request().method() === 'PUT'
        ? route.fulfill({ status: 507, contentType: 'application/problem+json', body: JSON.stringify({ type: 'about:blank', title: 'Plein', status: 507, code: 'storage_full' }) })
        : route.fallback()
    , { times: 1 })
    await input.setInputFiles({ name: 'modele.xlsx', mimeType: XLSX, buffer: Buffer.from('PK\u0003\u0004') })
    await mockExpect(T(page, 'admin.template.error')).toHaveText('Le stockage du serveur est plein : libérez de la place avant d’importer.')
  })

  await step('P63.07', 'Import réussi : version 1 en service, listée avec l’auteur', async () => {
    const input = T(page, 'admin.template.file').locator('input[type=file]')
    await input.setInputFiles({ name: 'modele_national_2026.xlsx', mimeType: XLSX, buffer: Buffer.from('PK\u0003\u0004 classeur fictif') })
    await mockExpect(T(page, 'admin.template.current')).toContainText('modele_national_2026.xlsx')
    await mockExpect(T(page, 'admin.template.error')).toHaveCount(0)
    await mockExpect(T(page, 'admin.template.version.1')).toContainText('admin_dan')
    await mockExpect(T(page, 'admin.template.version.1')).toContainText('en service')
    await page.goto('/nids')
    await mockExpect(T(page, 'national_export.open')).toBeEnabled()
  })

  await step('P63.08', 'N° d’intervenant national : compte et fiche administrateur', async () => {
    await page.goto('/compte')
    await T(page, 'account.national_volunteer_id').fill('12a')
    await mockExpect(T(page, 'account.save')).toBeDisabled()
    await T(page, 'account.national_volunteer_id').fill('4321')
    await T(page, 'account.save').click()
    await mockExpect.poll(() => mock.callsTo('PATCH', '/me').at(-1)?.body).toMatchObject({ national_volunteer_id: '4321' })
    const alice = mock.state.users.find((u: { key: string }) => u.key === 'alice')!
    await page.goto(`/admin/utilisateurs/${alice.id}`)
    await T(page, 'admin.user.national_volunteer_id').fill('1234')
    await T(page, 'admin.user.national_volunteer_id.save').click()
    await mockExpect.poll(() => mock.callsTo('PUT', `/admin/users/${alice.id}/national-volunteer-id`).at(-1)?.body).toEqual({ national_volunteer_id: '1234' })
    mockExpect((alice as { national_volunteer_id?: string }).national_volunteer_id).toBe('1234')
  })
})

test('P63 Export au format national (Excel) sur le serveur réel @web', async ({ page, step }) => {
  const season = 2026

  await step('P63.10', 'Observateur confirmé et responsable de secteur : pas d’action dans les Nids, API refusée (403 national_export_forbidden)', async () => {
    await login(page, 'obs_alice')
    await expect(tid(page, 'topbar.account')).toBeVisible()
    await page.goto('/nids')
    await expect(tid(page, 'ws')).toBeVisible()
    await expect(tid(page, 'national_export.open')).toHaveCount(0)
    const res = await fetch(`${api}/auth/login`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ login: 'obs_alice', password }) })
    const { access_token } = await res.json()
    const refused = await fetch(`${api}/exports/nests.xlsx?season=${season}`, { headers: { authorization: `Bearer ${access_token}` } })
    expect(refused.status).toBe(403)
    expect((await refused.json()).code).toBe('national_export_forbidden')
    const coord = await fetch(`${api}/auth/login`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ login: 'coord_chloe', password }) })
    const sectorRefused = await fetch(`${api}/exports/nests.xlsx?season=${season}`, { headers: { authorization: `Bearer ${(await coord.json()).access_token}` } })
    expect(sectorRefused.status).toBe(403)
    expect((await sectorRefused.json()).code).toBe('national_export_forbidden')
    await logout(page)
  })

  await step('P63.11', 'Manageur de données : export de tous les nids de la saison depuis les Nids, classeur Excel', async () => {
    await login(page, 'gest_emma', { code: await freshTotp(TOTP_SECRET_EMMA) })
    await expect(tid(page, 'topbar.account')).toBeVisible()
    await page.goto('/nids')
    await expect(tid(page, 'national_export.open')).toBeEnabled()
    await tid(page, 'national_export.open').click()
    await tid(page, 'national_export.scope.all').check()
    await tid(page, 'national_export.season').fill(String(season))
    const response = page.waitForResponse((r) => r.url().includes('/exports/nests.xlsx'))
    const file = await download(page, () => tid(page, 'national_export.submit').click())
    const headers = (await response).headers()
    expect(file.name).toMatch(new RegExp(`^nids_${season}\\.(xlsx|zip)$`))
    expect(headers['content-type']).toBe(file.name.endsWith('.zip') ? 'application/zip' : XLSX)
    expect(isZip(file.path)).toBe(true)
    expect(file.size).toBeGreaterThan(1000)
    await logout(page)
  })

  await step('P63.12', 'Administrateur : le modèle fictif du seed est en service', async () => {
    await login(page, 'admin_dan', { code: await freshTotp() })
    await expect(tid(page, 'topbar.account')).toBeVisible()
    await page.goto('/admin/modele-national')
    await expect(tid(page, 'admin.template.current')).toContainText('Version')
    await expect(tid(page, 'admin.template.versions')).toContainText('1')
    await expect(tid(page, 'admin.template.empty')).toHaveCount(0)
  })

  await step('P63.13', 'Journées de terrain du secteur dans les feuilles « km », « Synthèse_action » et « Résumé_mission_rapace »', async () => {
    const auth = async () => {
      const res = await fetch(`${api}/auth/login`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ login: 'coord_chloe', password }) })
      return { authorization: `Bearer ${(await res.json()).access_token}` }
    }
    const sector = ids.SECTOR_NORD
    const list = await (await fetch(`${api}/field-days?year=${season}&sector_id=${sector}`, { headers: await auth() })).json()
    type Day = { day: string; author_id: string | null; staff: boolean; counted_km: number }
    const days: Day[] = list.items
    const volunteers = days.filter((d) => !d.staff).sort((a, b) => a.day.localeCompare(b.day))
    expect(volunteers.length).toBeGreaterThan(0)
    expect(volunteers.length).toBeLessThanOrEqual(44)
    const exported = await fetch(`${api}/exports/nests.xlsx?season=${season}&scope=sector&sector_id=${sector}`, { headers: { authorization: `Bearer ${await sessionToken(page.context())}` } })
    expect(exported.status).toBe(200)
    let files = unzip(Buffer.from(await exported.arrayBuffer()))
    if (!files.has('xl/workbook.xml')) files = unzip(files.get(`nids_${season}_1.xlsx`)!)
    const km = sheetXml(files, 'km')
    const excelDay = (iso: string) => String((Date.parse(`${iso}T00:00:00Z`) - Date.UTC(1899, 11, 30)) / 86_400_000)
    volunteers.forEach((d, i) => {
      expect(cell(km, `A${18 + i}`)).toBe(excelDay(d.day))
      expect(cell(km, `D${18 + i}`)).toBe(String(d.counted_km))
    })
    expect(cell(km, `B${18 + volunteers.length}`)).toBeUndefined()
    const volunteerKm = volunteers.reduce((n, d) => n + d.counted_km, 0)
    expect(cell(km, 'D62')).toBe(volunteerKm === 0 ? '' : String(volunteerKm))
    expect(km).toMatch(/<c r="D62"[^>]*><f>IF\(SUM\(D18:D61\)=0,(&quot;|")(&quot;|"),SUM\(D18:D61\)\)<\/f>/)
    expect(cell(sheetXml(files, 'Synthèse_action'), 'D10')).toBe(volunteerKm === 0 ? '' : String(volunteerKm))
    const summary = sheetXml(files, 'Résumé_mission_rapace')
    expect(cell(summary, 'R14')).toBe(String(days.reduce((n, d) => n + d.counted_km, 0)))
    expect(cell(summary, 'M9')).toBe(String(new Set(days.filter((d) => !d.staff && d.author_id).map((d) => d.author_id)).size))
  })
})
