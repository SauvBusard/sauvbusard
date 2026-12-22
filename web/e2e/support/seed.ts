import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const seedDir = process.env.QA_SEED_DIR ?? join(process.cwd(), 'seed')

export const ids: Record<string, string> = JSON.parse(readFileSync(join(seedDir, 'ids.json'), 'utf8'))
export const expected = JSON.parse(readFileSync(join(seedDir, 'expected.json'), 'utf8'))
export const dataset = JSON.parse(readFileSync(join(seedDir, 'dataset.json'), 'utf8'))
export const apiUrl = process.env.QA_API_URL ?? 'http://127.0.0.1:8787'
export const password = 'Busard-QA-2026!'

export async function apiLogin(email: string): Promise<string> {
  const res = await fetch(`${apiUrl}/api/v1/auth/login`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email, password })
  })
  if (!res.ok) throw new Error(`login ${email}: ${res.status}`)
  const body = (await res.json()) as { access_token: string }
  return body.access_token
}
