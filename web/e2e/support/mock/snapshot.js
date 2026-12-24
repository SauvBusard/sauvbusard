import { createHash, randomBytes } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

export const SNAPSHOT_DIR = join(__dirname, '..', '..', '..', 'public', 'sample-snapshot');
export const MAX_TOKENS = 5;

const TYPES = { '.csv': 'text/csv', '.json': 'application/json', '.geojson': 'application/geo+json' };
const CORS_HEADERS = 'Authorization, Range, If-Range, If-None-Match';

export const isSnapshotUrl = (url) => /^\/(sample-)?snapshot\/[^/]+$/.test(url.pathname) && !url.pathname.includes('/api/');

export const accessTokenOf = (state, user) => `t-${user.id}${state.accessGen ? `.${state.accessGen}` : ''}`;

function userOfBearer(state, bearer) {
  if (bearer.startsWith('sbp_')) {
    const token = (state.tokens ?? []).find((t) => t.token === bearer && !t.revoked && Date.parse(t.expires_at) > Date.now());
    if (!token) return null;
    token.last_used_at = new Date().toISOString();
    return state.users.find((u) => u.id === token.user_id) ?? null;
  }
  const m = /^t-(.+?)(?:\.(\d+))?$/.exec(bearer);
  if (!m || Number(m[2] ?? 0) !== (state.accessGen ?? 0)) return null;
  return state.users.find((u) => u.id === m[1]) ?? null;
}

export function snapshotHandler(state, calls) {
  return async (route) => {
    const req = route.request();
    const url = new URL(req.url());
    const file = url.pathname.split('/').pop();
    const origin = req.headers().origin;
    const cors = origin ? { 'access-control-allow-origin': origin, vary: 'Origin', 'access-control-allow-headers': CORS_HEADERS, 'access-control-expose-headers': 'ETag' } : {};
    if (req.method() === 'OPTIONS') return route.fulfill({ status: 204, headers: { ...cors, 'access-control-allow-methods': 'GET, HEAD' } });
    const authorization = req.headers().authorization ?? null;
    const entry = { method: req.method(), file, authorization, ifNoneMatch: req.headers()['if-none-match'] ?? null, status: 0 };
    calls.push(entry);
    const fail = (status, code, title) => {
      entry.status = status;
      return route.fulfill({
        status,
        contentType: 'application/json',
        headers: { 'cache-control': 'no-store', ...cors },
        body: JSON.stringify({ type: 'about:blank', title, status, code }),
      });
    };
    const bearer = /^Bearer (.+)$/.exec(authorization ?? '')?.[1];
    const user = bearer ? userOfBearer(state, bearer) : null;
    if (!user) return fail(401, bearer && /^t-/.test(bearer) ? 'token_expired' : 'unauthorized', 'Authentification requise');
    if (user.status !== 'active') return fail(403, `account_${user.status}`, 'Compte non actif');
    if (user.role === 'observer' || (bearer.startsWith('sbp_') && !['data_manager', 'admin'].includes(user.role))) return fail(403, 'grade_insufficient', 'Grade insuffisant');
    const path = join(SNAPSHOT_DIR, file);
    if (!/^[\w.-]+$/.test(file) || !existsSync(path)) return fail(404, 'not_found', 'Introuvable');
    const body = readFileSync(path);
    const etag = `"${createHash('sha256').update(body).digest('hex').slice(0, 32)}"`;
    const headers = { etag, 'cache-control': 'private, max-age=300, must-revalidate', ...cors };
    if (entry.ifNoneMatch === etag) {
      entry.status = 304;
      return route.fulfill({ status: 304, headers });
    }
    entry.status = 200;
    return route.fulfill({ status: 200, contentType: TYPES[file.slice(file.lastIndexOf('.'))] ?? 'application/octet-stream', headers, body });
  };
}

export function tokenRoutes({ p, method, body, state, current, auth, json, problem, noContent, now, byId }) {
  let m;
  if (p === '/me/tokens' && method === 'GET') {
    if (!auth()) return true;
    const own = (state.tokens ?? []).filter((t) => t.user_id === current.id && !t.revoked);
    json(200, own.map(({ id, name, created_at, expires_at, last_used_at, scopes }) => ({ id, name, created_at, expires_at, last_used_at, scopes: scopes ?? ['read'] })).reverse());
    return true;
  }
  if (p === '/me/tokens' && method === 'POST') {
    if (!auth()) return true;
    if (!['data_manager', 'admin'].includes(current.role)) {
      problem(403, 'grade_insufficient', undefined, { required_grade: 'data_manager' });
      return true;
    }
    const name = String(body?.name ?? '').trim();
    const days = body?.expires_in_days ?? 90;
    const scopes = body?.scopes ?? ['read'];
    const scopesOk = Array.isArray(scopes) && scopes.includes('read') && scopes.every((s) => s === 'read' || s === 'write');
    if (name.length < 1 || name.length > 60 || !Number.isInteger(days) || days < 1 || days > 365 || !scopesOk) {
      problem(422, 'validation', undefined, { errors: [{ field: !scopesOk ? 'scopes' : name.length < 1 || name.length > 60 ? 'name' : 'expires_in_days', message: 'invalid' }] });
      return true;
    }
    if (body?.password !== current.password) {
      problem(401, 'invalid_credentials');
      return true;
    }
    if (current.totp_enabled && String(body?.code ?? '').replace(/\s/g, '') !== '123456') {
      problem(401, 'mfa_invalid');
      return true;
    }
    state.tokens ??= [];
    const active = state.tokens.filter((t) => t.user_id === current.id && !t.revoked && Date.parse(t.expires_at) > Date.now());
    if (active.length >= MAX_TOKENS) {
      problem(409, 'token_limit_reached');
      return true;
    }
    const created = now();
    const token = {
      id: `tok-${randomBytes(4).toString('hex')}`,
      user_id: current.id,
      name,
      token: `sbp_${randomBytes(24).toString('base64url')}`,
      created_at: created,
      expires_at: new Date(Date.now() + days * 86400000).toISOString(),
      last_used_at: null,
      revoked: false,
      scopes: scopes.includes('write') ? ['read', 'write'] : ['read'],
    };
    state.tokens.push(token);
    json(201, { id: token.id, name: token.name, token: token.token, created_at: token.created_at, expires_at: token.expires_at, scopes: token.scopes });
    return true;
  }
  if ((m = /^\/me\/tokens\/([^/]+)$/.exec(p)) && method === 'DELETE') {
    if (!auth()) return true;
    const token = (state.tokens ?? []).find((t) => t.id === m[1] && t.user_id === current.id && !t.revoked);
    if (!token) {
      problem(404, 'not_found');
      return true;
    }
    token.revoked = true;
    noContent();
    return true;
  }
  return false;
}
