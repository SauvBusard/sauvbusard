import { test, expect } from './support/step'
import { tid } from './support/web'
import { apiUrl, password } from './support/seed'
import { login } from './support/real'
import { token } from './support/card'

const webOrigin = new URL(process.env.QA_WEB_URL ?? 'http://127.0.0.1:18789').origin

const accessTokenOf = (pseudonym: string) => token(pseudonym)

const snapshot = (file: string, init: RequestInit = {}) => fetch(`${apiUrl}/snapshot/${file}`, init)
const bearer = (token: string, extra: Record<string, string> = {}) => ({ headers: { authorization: `Bearer ${token}`, ...extra } })

test('P54 Snapshot réservé aux membres validés sur le serveur réel @web', async ({ page, step }) => {
  let secret = ''

  await step('P54.30', 'Sans jeton ou avec un jeton invalide : 401', async () => {
    for (const file of ['manifest.json', 'observations.csv', 'nests.csv', 'departements.geojson']) {
      const res = await snapshot(file)
      expect(res.status, file).toBe(401)
      expect(((await res.json()) as { code: string }).code).toBe('unauthorized')
    }
    expect((await snapshot('manifest.json', bearer('sbp_invalide'))).status).toBe(401)
    expect((await snapshot('manifest.json', { method: 'HEAD' })).status).toBe(401)
  })

  await step('P54.31', 'Compte en attente : 403 account_pending', async () => {
    const token = await accessTokenOf('obs_attente')
    const res = await snapshot('manifest.json', bearer(token))
    expect(res.status).toBe(403)
    expect(((await res.json()) as { code: string }).code).toBe('account_pending')
  })

  await step('P54.32', 'Membre : ETag, 304, Range, CORS limité au site', async () => {
    const token = await accessTokenOf('obs_alice')
    const first = await snapshot('observations.csv', bearer(token))
    expect(first.status).toBe(200)
    const etag = first.headers.get('etag')
    expect(etag).toMatch(/^"/)
    expect(first.headers.get('cache-control')).toMatch(/private/)
    expect((await snapshot('observations.csv', bearer(token, { 'if-none-match': etag! }))).status).toBe(304)
    expect((await snapshot('observations.csv', bearer(token, { range: 'bytes=0-9' }))).status).toBe(206)
    const preflight = await snapshot('manifest.json', {
      method: 'OPTIONS',
      headers: { origin: webOrigin, 'access-control-request-method': 'GET', 'access-control-request-headers': 'authorization' }
    })
    expect(preflight.headers.get('access-control-allow-origin')).toBe(webOrigin)
    expect(preflight.headers.get('access-control-allow-headers')?.toLowerCase()).toContain('authorization')
    const foreign = await snapshot('manifest.json', { method: 'OPTIONS', headers: { origin: 'https://autre.example.test', 'access-control-request-method': 'GET', 'access-control-request-headers': 'authorization' } })
    expect(foreign.headers.get('access-control-allow-origin')).not.toBe('https://autre.example.test')
  })

  await step('P54.33', 'Jeton d’accès : snapshot oui, API non, puis révocation', async () => {
    await login(page, 'admin_sans2fa', { next: '/compte/securite' })
    await tid(page, 'account.tokens.create').click()
    await tid(page, 'account.tokens.name').fill('qa réel')
    await tid(page, 'account.tokens.password').fill(password)
    await tid(page, 'account.tokens.submit').click()
    await expect(tid(page, 'account.tokens.secret')).toHaveText(/^sbp_/)
    secret = (await tid(page, 'account.tokens.secret').innerText()).trim()
    await tid(page, 'account.tokens.done').click()
    expect((await snapshot('manifest.json', bearer(secret))).status).toBe(200)
    const me = await fetch(`${apiUrl}/api/v1/me`, bearer(secret))
    expect(me.status).toBe(403)
    expect(((await me.json()) as { code: string }).code).toBe('personal_token_not_allowed')
    const write = await fetch(`${apiUrl}/api/v1/observations/${crypto.randomUUID()}`, { method: 'DELETE', ...bearer(secret) })
    expect(write.status).toBe(403)
    expect(((await write.json()) as { code: string }).code).toBe('token_scope_insufficient')
    const row = tid(page, 'account.tokens.list').locator('tbody tr').first()
    await expect(row).toContainText('qa réel')
    await row.getByRole('button', { name: /Révoquer/ }).click()
    await tid(page, 'account.tokens.confirm.ok').click()
    await expect(tid(page, 'account.tokens.empty')).toBeVisible()
    expect((await snapshot('manifest.json', bearer(secret))).status).toBe(401)
  })

  await step('P54.34', 'Jeton autorisé à modifier : crée puis met à la corbeille, journalisé', async () => {
    await tid(page, 'account.tokens.create').click()
    await tid(page, 'account.tokens.name').fill('qa écriture')
    await tid(page, 'account.tokens.write').check()
    await expect(tid(page, 'account.tokens.write_warning')).toBeVisible()
    await tid(page, 'account.tokens.password').fill(password)
    await tid(page, 'account.tokens.submit').click()
    await expect(tid(page, 'account.tokens.secret')).toHaveText(/^sbp_/)
    const writer = (await tid(page, 'account.tokens.secret').innerText()).trim()
    await tid(page, 'account.tokens.done').click()
    const id = crypto.randomUUID()
    const stamp = new Date(Date.now() - 60_000).toISOString()
    const json = (body: unknown) => ({ ...bearer(writer, { 'content-type': 'application/json' }), body: JSON.stringify(body) })
    const created = await fetch(`${apiUrl}/api/v1/observations`, {
      method: 'POST',
      ...json({ id, created_at: stamp, updated_at: stamp, observed_at: stamp, lat: 48.69012, lon: 6.18234, location_source: 'map', species: 'pygargus', sex: 'male', breeding_index: 1, tag_status: 'undefined', melanistic: false, count: 1, notes: 'qa jeton' })
    })
    expect(created.status).toBe(201)
    expect((await fetch(`${apiUrl}/api/v1/observations/${id}`, { method: 'DELETE', ...bearer(writer) })).status).toBe(204)
    const account = await fetch(`${apiUrl}/api/v1/me/tokens`, bearer(writer))
    expect(((await account.json()) as { code: string }).code).toBe('personal_token_not_allowed')
    await page.reload()
    await expect(tid(page, 'account.security_events')).toContainText('Modification via jeton personnel « qa écriture » (création : observation)')
    await expect(tid(page, 'account.security_events')).toContainText('Modification via jeton personnel « qa écriture » (mise à la corbeille : observation)')
    const row = tid(page, 'account.tokens.list').locator('tbody tr').filter({ hasText: 'qa écriture' })
    await expect(row).toContainText('Modification')
    await row.getByRole('button', { name: /Révoquer/ }).click()
    await tid(page, 'account.tokens.confirm.ok').click()
    await expect(row).toHaveCount(0)
    expect((await fetch(`${apiUrl}/api/v1/observations/${id}`, bearer(writer))).status).toBe(401)
  })
})
