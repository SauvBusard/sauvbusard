import { test, expect } from './support/step'
import { tid, download, readText } from './support/web'
import { apiUrl, ids, password } from './support/seed'
import { freshTotp, login } from './support/real'

const api = `${apiUrl}/api/v1`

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

async function items(path: string, bearer: string): Promise<{ actor_pseudonym: string; entity_id: string }[]> {
  const res = await call(path, bearer)
  if (!res.ok) throw new Error(`GET ${path} : ${res.status} ${await res.text()}`)
  return (await res.json()).items
}

const call = (path: string, bearer: string, init: RequestInit = {}) =>
  fetch(`${api}${path}`, { ...init, headers: { authorization: `Bearer ${bearer}`, 'content-type': 'application/json', ...(init.headers ?? {}) } })

test('P50 Fiche exacte d’un nid sur le serveur réel @web', async ({ page, step }) => {
  const nest = ids.NEST_BRUNO

  await step('P50.01', 'Membre actif (observatrice confirmée) : confirmation sans mention d’audit, fichier nommé, une ligne de données', async () => {
    await login(page, 'obs_alice')
    await expect(tid(page, 'topbar.account')).toBeVisible()
    await page.goto(`/nids/${nest}`)
    await page.getByRole('button', { name: 'Plus d’actions' }).click()
    await tid(page, 'nest.export_sheet').click()
    const dialog = tid(page, 'nest.export_sheet.confirm.dialog')
    await expect(dialog).toContainText('membres vérifiés')
    await expect(dialog).not.toContainText(/audit|journal|votre nom/)
    const file = await download(page, () => tid(page, 'nest.export_sheet.confirm.ok').click())
    expect(file.name).toMatch(/^sauvbusard_fiche-exacte_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.csv$/)
    const text = readText(file.path).replace(/^\uFEFF/, '')
    const lines = text.split(/\r?\n/).filter(Boolean)
    expect(lines).toHaveLength(2)
    expect(lines[1]).toContain(nest)
    expect(lines[0]).toMatch(/lieu_dit/)
    expect(lines[0].split(',')).not.toContain('farmer_contact')
    expect(text).not.toMatch(/agriculteur|@example\.test/i)
  })

  await step('P50.02', 'Le journal ne garde que le téléchargement, plus la consultation du nid', async () => {
    const admin = await token('admin_dan', true)
    const exportRows = await items('/admin/audit?entity_type=export', admin)
    expect(exportRows.some((e) => e.actor_pseudonym === 'obs_alice' && e.entity_id.includes(nest))).toBe(true)
    expect((await call(`/admin/audit?entity_type=nest&entity_id=${nest}`, admin)).status).toBe(422)
    expect((await call(`/admin/audit?entity_type=observation`, admin)).status).toBe(422)
    const all = await items('/admin/audit', admin)
    expect(all.every((e) => (e as { entity_type?: string }).entity_type === 'export')).toBe(true)
  })

  await step('P50.03', 'Même fichier pour une responsable de secteur et un autre membre ; nid absent : 404 ; anonyme : 401', async () => {
    const chloe = await token('coord_chloe')
    const alice = await token('obs_alice')
    const asChloe = await call(`/exports/nests.csv?exact=true&nest_id=${nest}`, chloe)
    const asAlice = await call(`/exports/nests.csv?exact=true&nest_id=${nest}`, alice)
    expect(asChloe.status).toBe(200)
    expect(asAlice.status).toBe(200)
    expect(await asAlice.text()).toBe(await asChloe.text())
    expect((await call(`/exports/nests.csv?exact=true&nest_id=019b0000-ffff-7000-8000-000000000000`, alice)).status).toBe(404)
    expect((await fetch(`${api}/exports/nests.csv?exact=true&nest_id=${nest}`)).status).toBe(401)
  })
})
