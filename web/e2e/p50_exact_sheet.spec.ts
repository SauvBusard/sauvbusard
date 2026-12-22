import { test, expect } from './support/step'
import { tid, download, readText } from './support/web'
import { apiUrl, ids, password } from './support/seed'
import { login, totp } from './support/real'

const api = `${apiUrl}/api/v1`

async function token(pseudonym: string, withCode = false, drift = 0): Promise<string> {
  const post = (path: string, body: unknown) => fetch(`${api}${path}`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) })
  const first = await (await post('/auth/login', { login: pseudonym, password })).json()
  if (!withCode) return first.access_token
  const second = await (await post('/auth/login/mfa', { mfa_token: first.mfa_token, code: totp(undefined, Date.now() + drift) })).json()
  return second.access_token
}

const call = (path: string, bearer: string, init: RequestInit = {}) =>
  fetch(`${api}${path}`, { ...init, headers: { authorization: `Bearer ${bearer}`, 'content-type': 'application/json', ...(init.headers ?? {}) } })

test('P50 Fiche exacte d’un nid sur le serveur réel @web', async ({ page, step }) => {
  const nest = ids.NEST_BRUNO

  await step('P50.01', 'Coordinateur du secteur : confirmation, fichier nommé, une ligne de données', async () => {
    await login(page, 'coord_chloe')
    await expect(tid(page, 'topbar.account')).toBeVisible()
    await page.goto(`/nids/${nest}`)
    await page.getByRole('button', { name: 'Plus d’actions' }).click()
    await tid(page, 'nest.export_sheet').click()
    await expect(tid(page, 'nest.export_sheet.confirm.dialog')).toContainText('journal d’audit')
    const file = await download(page, () => tid(page, 'nest.export_sheet.confirm.ok').click())
    expect(file.name).toMatch(/^sauvbusard_fiche-exacte_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.csv$/)
    const lines = readText(file.path).replace(/^\uFEFF/, '').split(/\r?\n/).filter(Boolean)
    expect(lines).toHaveLength(2)
    expect(lines[1]).toContain(nest)
  })

  await step('P50.02', 'Le journal d’audit contient l’accès à ce nid, au nom du coordinateur', async () => {
    const admin = await token('admin_dan', true)
    const nestRows = await (await call(`/admin/audit?entity_type=nest&entity_id=${nest}`, admin)).json()
    expect(nestRows.items.some((e: { actor_pseudonym: string; entity_id: string }) => e.actor_pseudonym === 'coord_chloe' && e.entity_id === nest)).toBe(true)
    const exportRows = await (await call('/admin/audit?entity_type=export', admin)).json()
    expect(exportRows.items.some((e: { actor_pseudonym: string; entity_id: string }) => e.actor_pseudonym === 'coord_chloe' && e.entity_id.includes(nest))).toBe(true)
    const lonely = await call(`/admin/audit?entity_id=${nest}`, admin)
    expect(lonely.status).toBe(422)
  })

  await step('P50.03', 'Coordinateur d’un autre secteur et observateur : refusés, nid absent : 404', async () => {
    const admin = await token('admin_dan', true, 30_000)
    const alice = ids.USER_ALICE
    const created = await call('/sectors', admin, {
      method: 'POST',
      body: JSON.stringify({ name: 'Secteur Sud (test P50)', geometry: { type: 'Polygon', coordinates: [[[7.4, 47.9], [7.6, 47.9], [7.6, 48.1], [7.4, 48.1], [7.4, 47.9]]] } }),
    })
    expect(created.status).toBe(201)
    const sector = (await created.json()).id as string
    try {
      const promoted = await call(`/admin/users/${alice}/role`, admin, { method: 'PUT', body: JSON.stringify({ role: 'coordinator', sector_ids: [sector] }) })
      expect(promoted.status).toBe(200)
      const other = await token('obs_alice')
      expect((await call(`/exports/nests.csv?exact=true&nest_id=${nest}`, other)).status).toBe(403)
      expect((await call(`/exports/nests.csv?exact=true&nest_id=019b0000-ffff-7000-8000-000000000000`, other)).status).toBe(404)
    } finally {
      await call(`/admin/users/${alice}/role`, admin, { method: 'PUT', body: JSON.stringify({ role: 'observer' }) })
      await call(`/sectors/${sector}`, admin, { method: 'DELETE' })
    }
    const plain = await token('obs_alice')
    expect((await call(`/exports/nests.csv?exact=true&nest_id=${nest}`, plain)).status).toBe(403)
  })
})
