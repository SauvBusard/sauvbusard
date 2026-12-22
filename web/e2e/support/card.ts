import { readdirSync, readFileSync, existsSync } from 'node:fs'
import { join } from 'node:path'
import type { BrowserContext, Page } from '@playwright/test'
import { expect } from '@playwright/test'
import { apiUrl, password } from './seed'
import { login, totp } from './real'

const seedDir = process.env.QA_SEED_DIR ?? join(process.cwd(), 'seed')
const webOrigin = new URL(process.env.QA_WEB_URL ?? 'http://127.0.0.1:18789').origin
export const api = `${apiUrl}/api/v1`
export const cardFile = (name: string): string => join(seedDir, 'images', name)
export const cardBytes = (name: string): Buffer => readFileSync(cardFile(name))

export type Reply = { status: number; code: string | null; headers: Headers; body: Buffer; json: any }

export async function call(path: string, bearer: string | null, init: RequestInit = {}): Promise<Reply> {
  const headers: Record<string, string> = { ...(init.headers as Record<string, string> | undefined) }
  if (bearer) headers.authorization = `Bearer ${bearer}`
  if (typeof init.body === 'string') headers['content-type'] ??= 'application/json'
  const send = () => fetch(`${api}${path}`, { ...init, headers })
  // The server closes the connection after refusing an oversized body; the next pooled request can then fail before being sent.
  const res = await send().catch(() => send())
  const body = Buffer.from(await res.arrayBuffer())
  let json: any = null
  if ((res.headers.get('content-type') ?? '').includes('json')) {
    try {
      json = JSON.parse(body.toString('utf8'))
    } catch {}
  }
  return { status: res.status, code: json?.code ?? null, headers: res.headers, body, json }
}

export async function token(pseudonym: string, pass = password): Promise<string> {
  const res = await call('/auth/login', null, { method: 'POST', body: JSON.stringify({ login: pseudonym, password: pass }) })
  if (!res.json?.access_token) throw new Error(`login ${pseudonym}: ${res.status} ${res.code}`)
  return res.json.access_token
}

export async function sessionToken(context: BrowserContext): Promise<string> {
  const res = await context.request.post(`${api}/auth/refresh`, { headers: { origin: webOrigin, 'x-requested-with': 'sauvbusard' } })
  if (!res.ok()) throw new Error(`refresh: ${res.status()}`)
  return (await res.json()).access_token
}

export function multipart(bytes: Buffer, filename = 'card.jpg', type = 'image/jpeg'): FormData {
  const form = new FormData()
  form.append('file', new Blob([new Uint8Array(bytes)], { type }), filename)
  return form
}

export const putCard = (bearer: string | null, bytes: Buffer, type = 'image/jpeg') => call('/me/membership-card', bearer, { method: 'PUT', body: multipart(bytes, 'card', type) })

export async function adminLogin(page: Page): Promise<void> {
  await login(page, 'admin_dan')
  await expect(page.getByTestId('auth.mfa.screen')).toBeVisible()
  for (const offset of [0, 30_000]) {
    await page.getByTestId('auth.mfa.code').fill(totp(undefined, Date.now() + offset))
    await page.getByTestId('auth.mfa.submit').click()
    const outcome = await Promise.race([
      page.getByTestId('topbar.account').waitFor({ state: 'visible' }).then(() => 'ok'),
      page.getByTestId('auth.error').waitFor({ state: 'visible' }).then(() => 'refused')
    ])
    if (outcome === 'ok') return
  }
  throw new Error('admin_dan: code refused twice')
}

export const hasExif = (jpeg: Buffer): boolean => jpeg.includes(Buffer.from('Exif\0\0', 'binary'))

export const isJpeg = (bytes: Buffer): boolean => bytes[0] === 0xff && bytes[1] === 0xd8

export function storedCards(): string[] | null {
  const dir = process.env.QA_PHOTO_DIR
  if (!dir) return null
  const cards = join(dir, 'private', 'membership-cards')
  return existsSync(cards) ? readdirSync(cards).filter((f) => f.endsWith('.jpg')) : []
}
