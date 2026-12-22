import { createHash } from 'node:crypto';
import { createReadStream, createWriteStream } from 'node:fs';
import { chmod, mkdir, readFile, rename, rm, stat, writeFile } from 'node:fs/promises';
import { dirname } from 'node:path';
import { Readable, Transform } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import { VERSION } from './version.js';

export class AuthError extends Error {
  constructor(
    readonly kind: 'unauthenticated' | 'inactive' | 'forbidden',
    message: string,
  ) {
    super(message);
  }
}

export async function ensureDir(dir: string): Promise<void> {
  await mkdir(dir, { recursive: true, mode: 0o700 });
  await chmod(dir, 0o700).catch(() => undefined);
}

async function authFailure(response: Response): Promise<AuthError> {
  let code = '';
  try {
    code = ((await response.json()) as { error?: { code?: string } }).error?.code ?? '';
  } catch {
    code = '';
  }
  if (response.status === 401) {
    return new AuthError('unauthenticated', "Jeton refusé par le serveur : invalide, expiré ou révoqué. Créez-en un nouveau sur le site (Compte > Sécurité > Jetons d'accès) et mettez à jour SAUVBUSARD_TOKEN.");
  }
  if (code === 'account_not_active') {
    return new AuthError('inactive', "Compte non approuvé ou désactivé : l'accès aux données est réservé aux membres inscrits et validés par un administrateur.");
  }
  return new AuthError('forbidden', `Accès refusé par le serveur (HTTP 403${code ? `, ${code}` : ''}).`);
}

export function assertSafeUrl(url: string): URL {
  const parsed = new URL(url);
  const local = parsed.hostname === 'localhost' || parsed.hostname === '127.0.0.1' || parsed.hostname === '[::1]';
  if (parsed.protocol !== 'https:' && !(parsed.protocol === 'http:' && local)) {
    throw new Error(`URL refusée (HTTPS requis) : ${url}`);
  }
  return parsed;
}

async function request(url: string, timeoutMs: number, etag?: string, token?: string | null): Promise<Response> {
  assertSafeUrl(url);
  const headers: Record<string, string> = { 'user-agent': `sauvbusard-mcp/${VERSION}`, accept: '*/*' };
  if (etag) headers['if-none-match'] = etag;
  if (token) headers.authorization = `Bearer ${token}`;
  const response = await fetch(url, { headers, signal: AbortSignal.timeout(timeoutMs), redirect: 'follow' });
  if (token && (response.status === 401 || response.status === 403)) throw await authFailure(response);
  return response;
}

const exists = (path: string) => stat(path).then(() => true, () => false);

export interface CachedText {
  text: string | null;
  etag: string | null;
  origin: 'network' | 'revalidated' | 'cache' | 'missing';
  warning?: string;
}

export async function fetchTextCached(options: {
  url: string;
  file: string;
  offline: boolean;
  timeoutMs: number;
  token?: string | null;
}): Promise<CachedText> {
  const { url, file, offline, timeoutMs, token } = options;
  const etagFile = `${file}.etag`;
  const cached = (await exists(file)) ? await readFile(file, 'utf8') : null;
  const cachedEtag = cached !== null && (await exists(etagFile)) ? (await readFile(etagFile, 'utf8')).trim() : null;
  if (offline) {
    return cached === null
      ? { text: null, etag: null, origin: 'missing', warning: 'mode hors ligne et aucun cache' }
      : { text: cached, etag: cachedEtag, origin: 'cache' };
  }
  try {
    const response = await request(url, timeoutMs, cachedEtag ?? undefined, token);
    if (response.status === 304 && cached !== null) {
      await response.body?.cancel();
      return { text: cached, etag: cachedEtag, origin: 'revalidated' };
    }
    if (response.status === 404 || response.status === 410) {
      await response.body?.cancel();
      return { text: null, etag: null, origin: 'missing', warning: `${url} : HTTP ${response.status}` };
    }
    if (!response.ok) {
      await response.body?.cancel();
      throw new Error(`HTTP ${response.status}`);
    }
    const text = await response.text();
    const etag = response.headers.get('etag');
    await ensureDir(dirname(file));
    await writeFile(file, text, { mode: 0o600 });
    if (etag) await writeFile(etagFile, etag, { mode: 0o600 });
    else await rm(etagFile, { force: true });
    return { text, etag, origin: 'network' };
  } catch (error) {
    if (error instanceof AuthError) throw error;
    const reason = error instanceof Error ? error.message : String(error);
    return cached === null
      ? { text: null, etag: null, origin: 'missing', warning: `${url} injoignable (${reason})` }
      : { text: cached, etag: cachedEtag, origin: 'cache', warning: `${url} injoignable (${reason}), cache utilisé` };
  }
}

export async function sha256File(path: string): Promise<string> {
  const hash = createHash('sha256');
  for await (const chunk of createReadStream(path)) hash.update(chunk as Buffer);
  return hash.digest('hex');
}

export async function downloadVerified(options: {
  url: string;
  dest: string;
  sha256: string;
  bytes: number;
  timeoutMs: number;
  token?: string | null;
}): Promise<void> {
  const { url, dest, sha256, bytes, timeoutMs, token } = options;
  const response = await request(url, timeoutMs, undefined, token);
  if (!response.ok || !response.body) {
    await response.body?.cancel();
    throw new Error(`${url} : HTTP ${response.status}`);
  }
  await ensureDir(dirname(dest));
  const tmp = `${dest}.part-${process.pid}`;
  const hash = createHash('sha256');
  let size = 0;
  const meter = new Transform({
    transform(chunk: Buffer, _encoding, callback) {
      hash.update(chunk);
      size += chunk.length;
      callback(null, chunk);
    },
  });
  try {
    await pipeline(Readable.fromWeb(response.body as never), meter, createWriteStream(tmp, { mode: 0o600 }));
    if (size !== bytes || hash.digest('hex') !== sha256.toLowerCase()) {
      throw new Error(`${url} : intégrité invalide (taille ou SHA-256 différents du manifest)`);
    }
    await rename(tmp, dest);
  } finally {
    await rm(tmp, { force: true });
  }
}
