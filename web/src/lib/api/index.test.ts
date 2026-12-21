import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { SessionManager } from '../session/manager';

const holder = vi.hoisted(() => ({ fetch: null as null | ((input: string, init?: RequestInit) => Promise<Response>) }));

vi.mock('../session/index.svelte', () => ({
  authorizedFetch: (input: string, init?: RequestInit) => holder.fetch!(input, init),
}));

import { ApiError, api, apiResponse, apiUrl, etagOf, fillPath, isStale, quoteEtag, request, serverRecordOf, unquoteEtag } from './index';

const json = (status: number, body?: unknown, headers: Record<string, string> = {}) =>
  status === 204
    ? new Response(null, { status })
    : new Response(JSON.stringify(body ?? {}), { status, headers: { 'Content-Type': 'application/json', ...headers } });

beforeEach(() => {
  vi.stubGlobal('window', { location: { origin: 'http://site.test' } });
});

afterEach(() => {
  vi.unstubAllGlobals();
  holder.fetch = null;
});

describe('apiUrl', () => {
  it('sorts query keys and drops empty values, joins arrays', () => {
    const url = new URL(apiUrl('/observations', { z: 1, a: 'x', empty: '', none: null, undef: undefined, species: ['a', 'b'], flag: false }));
    expect(url.pathname).toBe('/api/v1/observations');
    expect(url.search).toBe('?a=x&flag=false&species=a%2Cb&z=1');
  });
});

describe('etag helpers', () => {
  it('quotes once and unquotes', () => {
    expect(quoteEtag('2026-06-14T07:32:00.000Z')).toBe('"2026-06-14T07:32:00.000Z"');
    expect(quoteEtag('"v"')).toBe('"v"');
    expect(unquoteEtag('W/"v"')).toBe('v');
    expect(unquoteEtag(null)).toBeNull();
    expect(etagOf({ updated_at: 'x' })).toBe('x');
    expect(etagOf(null)).toBeUndefined();
  });
});

describe('fillPath', () => {
  it('encodes values and rejects missing ones', () => {
    expect(fillPath('/nests/{id}/visits/{vid}', { id: 'a b', vid: 3 })).toBe('/nests/a%20b/visits/3');
    expect(() => fillPath('/nests/{id}', {})).toThrow();
  });
});

describe('api', () => {
  it('sends JSON, If-Match quoted, and returns body and etag', async () => {
    const seen: { url: string; init: RequestInit }[] = [];
    holder.fetch = async (url, init) => {
      seen.push({ url, init: init! });
      return json(200, { id: 'o1' }, { ETag: '"2026-01-01T00:00:00.000Z"' });
    };
    const res = await apiResponse<{ id: string }>('/observations/o1', { method: 'PUT', body: { a: 1 }, ifMatch: '2026-01-01T00:00:00.000Z' });
    expect(res).toEqual({ data: { id: 'o1' }, etag: '2026-01-01T00:00:00.000Z', status: 200 });
    const headers = seen[0]!.init.headers as Record<string, string>;
    expect(headers['If-Match']).toBe('"2026-01-01T00:00:00.000Z"');
    expect(headers['Content-Type']).toBe('application/json');
    expect(seen[0]!.init.body).toBe('{"a":1}');
  });

  it('returns undefined for 204', async () => {
    holder.fetch = async () => json(204);
    expect(await api('/x', { method: 'DELETE' })).toBeUndefined();
  });

  it('throws a typed ApiError with the Problem', async () => {
    holder.fetch = async () => json(422, { type: 'about:blank', title: 't', status: 422, code: 'validation', errors: [{ field: 'count', message: 'm' }] });
    const error: any = await api('/x').catch((e: unknown) => e);
    expect(error).toBeInstanceOf(ApiError);
    expect(error.status).toBe(422);
    expect(error.code).toBe('validation');
    expect(error.problem.errors[0].field).toBe('count');
  });

  it('maps network failures to ApiError(0, network) and rethrows aborts', async () => {
    holder.fetch = async () => {
      throw new TypeError('failed');
    };
    const error: any = await api('/x').catch((e: unknown) => e);
    expect(error.status).toBe(0);
    expect(error.code).toBe('network');
    holder.fetch = async () => {
      throw new DOMException('aborted', 'AbortError');
    };
    await expect(api('/x')).rejects.toMatchObject({ name: 'AbortError' });
  });

  it('exposes stale conflicts with the server record', async () => {
    holder.fetch = async () => json(412, { type: 'about:blank', title: 't', status: 412, code: 'stale', server_record: { id: 'o1', updated_at: 'v2' } });
    const error: any = await api('/x', { method: 'PUT', body: {}, ifMatch: 'v1' }).catch((e: unknown) => e);
    expect(isStale(error)).toBe(true);
    expect(serverRecordOf(error)).toEqual({ id: 'o1', updated_at: 'v2' });
    expect(isStale(new Error('x'))).toBe(false);
    expect(serverRecordOf(new Error('x'))).toBeNull();
  });

  it('builds typed requests from the generated paths', async () => {
    const seen: string[] = [];
    holder.fetch = async (url, init) => {
      seen.push(`${init?.method} ${new URL(url).pathname}${new URL(url).search}`);
      return json(200, { items: [] });
    };
    await request('get', '/search', { query: { q: 'abc', limit: 5 } });
    expect(seen).toEqual(['GET /api/v1/search?limit=5&q=abc']);
  });
});

describe('401 handling through the session manager', () => {
  it('refreshes once and replays the request with the new token', async () => {
    const calls: string[] = [];
    const manager = new SessionManager({
      transport: {
        apiUrl: 'http://api.test',
        fetch: (async (url: string, init: RequestInit = {}) => {
          const path = new URL(url).pathname;
          const auth = new Headers(init.headers).get('Authorization');
          calls.push(`${path} ${auth ?? '-'}`);
          if (path === '/auth/login')
            return json(200, { access_token: 'old', refresh_token: null, token_type: 'Bearer', expires_in: 900, user: { id: 'u1', status: 'active', role: 'observer' } });
          if (path === '/auth/refresh')
            return json(200, { access_token: 'new', refresh_token: null, token_type: 'Bearer', expires_in: 900, user: { id: 'u1', status: 'active', role: 'observer' } });
          return auth === 'Bearer old' ? json(401, { type: 't', title: 't', status: 401, code: 'token_expired' }) : json(200, { ok: true });
        }) as unknown as typeof fetch,
      },
      setTimer: () => 0,
      clearTimer: () => undefined,
      onChange: () => undefined,
      onSignedOut: () => undefined,
    });
    vi.stubGlobal('localStorage', { getItem: () => null, setItem: () => undefined, removeItem: () => undefined, length: 0, key: () => null });
    await manager.login('a', 'b');
    holder.fetch = (input, init) => manager.authorizedFetch(input, init);
    const body = await api<{ ok: boolean }>('/observations');
    expect(body.ok).toBe(true);
    expect(calls.filter((c) => c.startsWith('/auth/refresh'))).toHaveLength(1);
    expect(calls.filter((c) => c.startsWith('/api/v1/observations'))).toEqual(['/api/v1/observations Bearer old', '/api/v1/observations Bearer new']);
  });
});
