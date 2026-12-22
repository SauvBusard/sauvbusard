import { test, expect } from './support/step'
import { tid } from './support/web'
import { apiUrl, password } from './support/seed'
import { login } from './support/real'

const webOrigin = new URL(process.env.QA_WEB_URL ?? 'http://127.0.0.1:18789').origin

async function accessTokenOf(pseudonym: string): Promise<string> {
  const res = await fetch(`${apiUrl}/api/v1/auth/login`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-requested-with': 'sauvbusard' },
    body: JSON.stringify({ login: pseudonym, password, session: 'web' })
  })
  expect(res.status, pseudonym).toBe(200)
  return ((await res.json()) as { access_token: string }).access_token
}

const snapshot = (file: string, init: RequestInit = {}) => fetch(`${apiUrl}/snapshot/${file}`, init)
const bearer = (token: string, extra: Record<string, string> = {}) => ({ headers: { authorization: `Bearer ${token}`, ...extra } })

test('P54 Snapshot réservé aux membres validés sur le serveur réel @web', async ({ page, step }) => {
  let secret = ''

  await step('P54.30', 'Sans jeton ou avec un jeton invalide : 401', async () => {
    for (const file of ['manifest.json', 'observations.csv', 'nests.csv', 'departements.geojson']) {
      const res = await snapshot(file)
      expect(res.status, file).toBe(401)
      expect(((await res.json()) as { code: string }).code).toBe('unauthenticated')
    }
    expect((await snapshot('manifest.json', bearer('sbp_invalide'))).status).toBe(401)
    expect((await snapshot('manifest.json', { method: 'HEAD' })).status).toBe(401)
  })

  await step('P54.31', 'Compte en attente : 403 account_not_active', async () => {
    const token = await accessTokenOf('obs_attente')
    const res = await snapshot('manifest.json', bearer(token))
    expect(res.status).toBe(403)
    expect(((await res.json()) as { code: string }).code).toBe('account_not_active')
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
    await login(page, 'obs_alice', { next: '/compte/securite' })
    await tid(page, 'account.tokens.create').click()
    await tid(page, 'account.tokens.name').fill('qa réel')
    await tid(page, 'account.tokens.password').fill(password)
    await tid(page, 'account.tokens.submit').click()
    await expect(tid(page, 'account.tokens.secret')).toHaveText(/^sbp_/)
    secret = (await tid(page, 'account.tokens.secret').innerText()).trim()
    await tid(page, 'account.tokens.done').click()
    expect((await snapshot('manifest.json', bearer(secret))).status).toBe(200)
    expect([401, 403]).toContain((await fetch(`${apiUrl}/api/v1/me`, bearer(secret))).status)
    const row = tid(page, 'account.tokens.list').locator('tbody tr').first()
    await expect(row).toContainText('qa réel')
    await row.getByRole('button', { name: /Révoquer/ }).click()
    await tid(page, 'account.tokens.confirm.ok').click()
    await expect(tid(page, 'account.tokens.empty')).toBeVisible()
    expect((await snapshot('manifest.json', bearer(secret))).status).toBe(401)
  })
})
