import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { gateFor, SessionManager, type SessionDeps, type SessionSnapshot } from './manager';
import { hasUnsavedWork, registerUnsaved } from './unsaved';
import type { Me, TokenPair } from './types';

type Handler = (call: { init: RequestInit; index: number; body: any }) => Response | Promise<Response>;

const API = 'http://api.test';

function json(status: number, body?: unknown): Response {
  if (status === 204) return new Response(null, { status });
  return new Response(JSON.stringify(body ?? {}), { status, headers: { 'Content-Type': 'application/json' } });
}

function makeMe(id = 'u1', over: Partial<Me> = {}): Me {
  return {
    id,
    pseudonym: `pseudo-${id}`,
    display_name: null,
    role: 'observer',
    status: 'active',
    status_reason: null,
    locale: 'fr',
    created_at: '2026-01-01T00:00:00Z',
    coordinator_sector_ids: [],
    accepted_privacy_policy_version: '1',
    consent_required: false,
    totp_enabled: false,
    mfa_session: false,
    recovery_codes_remaining: 0,
    deletion_due_at: null,
    pending_approvals: null,
    open_reports: null,
    accepted_terms_version: '1',
    terms_required: false,
    membership_card: { state: 'not_required', submitted_at: null, resubmit_reason: null, requested_at: null, verified_at: null },
    ...over,
  };
}

function pair(id = 'u1', token = `tok-${id}`, expiresIn = 900, refreshToken: string | null = null): TokenPair {
  return { access_token: token, refresh_token: refreshToken, token_type: 'Bearer', expires_in: expiresIn, user: makeMe(id) };
}

function createFetch(routes: Record<string, Handler>) {
  const calls: { path: string; init: RequestInit; body: any }[] = [];
  const counts: Record<string, number> = {};
  const fn = (async (url: string, init: RequestInit = {}) => {
    const path = new URL(url).pathname;
    const body = typeof init.body === 'string' ? JSON.parse(init.body) : undefined;
    calls.push({ path, init, body });
    const index = counts[path] ?? 0;
    counts[path] = index + 1;
    const handler = routes[path];
    if (!handler) throw new Error(`route non prévue : ${path}`);
    return handler({ init, index, body });
  }) as unknown as typeof fetch;
  return { fn, calls, count: (path: string) => calls.filter((c) => c.path === path).length };
}

function createLocks(log: string[] = []) {
  let tail: Promise<unknown> = Promise.resolve();
  return {
    log,
    request<T>(name: string, callback: () => Promise<T>): Promise<T> {
      const run = tail.then(async () => {
        log.push(`start:${name}`);
        try {
          return await callback();
        } finally {
          log.push(`end:${name}`);
        }
      });
      tail = run.catch(() => undefined);
      return run;
    },
  };
}

function createBus() {
  const members: FakeChannel[] = [];
  class FakeChannel {
    listeners: ((e: MessageEvent<any>) => void)[] = [];
    closed = false;
    constructor() {
      members.push(this);
    }
    postMessage(message: any) {
      for (const other of members) {
        if (other === this || other.closed) continue;
        setTimeout(() => other.listeners.forEach((l) => l({ data: message } as MessageEvent<any>)), 0);
      }
    }
    addEventListener(_type: 'message', listener: (e: MessageEvent<any>) => void) {
      this.listeners.push(listener);
    }
    close() {
      this.closed = true;
    }
  }
  return { create: () => new FakeChannel() };
}

function createTimers() {
  const scheduled: { fn: () => void; ms: number; handle: number; cleared: boolean }[] = [];
  return {
    scheduled,
    setTimer: (fn: () => void, ms: number) => {
      const entry = { fn, ms, handle: scheduled.length + 1, cleared: false };
      scheduled.push(entry);
      return entry.handle;
    },
    clearTimer: (handle: unknown) => {
      const entry = scheduled.find((s) => s.handle === handle);
      if (entry) entry.cleared = true;
    },
    last: () => scheduled[scheduled.length - 1],
  };
}

function createStorage(initial: Record<string, string> = {}) {
  const map = new Map(Object.entries(initial));
  return {
    map,
    get length() {
      return map.size;
    },
    key: (i: number) => [...map.keys()][i] ?? null,
    getItem: (k: string) => map.get(k) ?? null,
    setItem: (k: string, v: string) => void map.set(k, v),
    removeItem: (k: string) => void map.delete(k),
    clear: () => map.clear(),
  };
}

const settle = async () => {
  for (let i = 0; i < 5; i++) await new Promise((r) => setTimeout(r, 0));
};

interface Rig {
  manager: SessionManager;
  fetch: ReturnType<typeof createFetch>;
  timers: ReturnType<typeof createTimers>;
  signedOut: string[];
  changes: SessionSnapshot[];
}

function rig(routes: Record<string, Handler>, extra: Partial<SessionDeps> = {}, fetchOverride?: ReturnType<typeof createFetch>): Rig {
  const f = fetchOverride ?? createFetch(routes);
  const timers = createTimers();
  const signedOut: string[] = [];
  const changes: SessionSnapshot[] = [];
  const manager = new SessionManager({
    transport: { apiUrl: API, fetch: f.fn },
    setTimer: timers.setTimer,
    clearTimer: timers.clearTimer,
    onChange: (s) => changes.push(s),
    onSignedOut: (r) => signedOut.push(r),
    ...extra,
  });
  return { manager, fetch: f, timers, signedOut, changes };
}

let storage: ReturnType<typeof createStorage>;
let session: ReturnType<typeof createStorage>;

beforeEach(() => {
  storage = createStorage();
  session = createStorage();
  vi.stubGlobal('localStorage', storage);
  vi.stubGlobal('sessionStorage', session);
});

afterEach(() => {
  vi.unstubAllGlobals();
});

describe('login', () => {
  it('forwards the remember-me choice', async () => {
    const r = rig({ '/auth/login': () => json(200, pair('u1', 'secret-token')) });
    await r.manager.login('alice', 'pw', true);
    expect(r.fetch.calls[0]!.body).toEqual({ login: 'alice', password: 'pw', session: 'web', remember: true });
  });

  it('sends web session, requested-with header and credentials include, stores no token', async () => {
    const r = rig({ '/auth/login': () => json(200, pair('u1', 'secret-token')) });
    const result = await r.manager.login('alice', 'pw');
    expect(result.kind).toBe('session');
    const call = r.fetch.calls[0]!;
    expect(call.body).toEqual({ login: 'alice', password: 'pw', session: 'web', remember: false });
    expect((call.init.headers as Record<string, string>)['X-Requested-With']).toBe('sauvbusard');
    expect(call.init.credentials).toBe('include');
    expect(r.manager.state.status).toBe('authenticated');
    expect(r.manager.accessToken).toBe('secret-token');
    expect(storage.map.size).toBe(0);
    expect(session.map.size).toBe(0);
  });

  it('returns an mfa result for a challenge, then loginMfa authenticates', async () => {
    const r = rig({
      '/auth/login': () => json(200, { mfa_required: true, mfa_token: 'mt', expires_in: 300 }),
      '/auth/login/mfa': () => json(200, pair('u1', 'after-mfa')),
    });
    const result = await r.manager.login('alice', 'pw');
    expect(result).toEqual({ kind: 'mfa', challenge: { mfa_required: true, mfa_token: 'mt', expires_in: 300 } });
    expect(r.manager.state.status).toBe('unknown');
    await r.manager.loginMfa('mt', '123456');
    expect(r.fetch.calls[1]!.body).toEqual({ mfa_token: 'mt', code: '123456' });
    expect(r.manager.state.status).toBe('authenticated');
    expect(r.manager.accessToken).toBe('after-mfa');
  });
});

describe('adopt', () => {
  it('switches to the pair returned by a password change without a refresh call', async () => {
    const r = rig({ '/auth/refresh': () => json(200, pair('u1', 'old')) });
    await r.manager.resume();
    r.manager.adopt(pair('u1', 'after-password'));
    expect(r.manager.accessToken).toBe('after-password');
    expect(r.manager.state.status).toBe('authenticated');
    expect(r.fetch.calls).toHaveLength(1);
  });
});

describe('resume', () => {
  it('adopts the session returned by /auth/refresh', async () => {
    const r = rig({ '/auth/refresh': () => json(200, pair('u1')) });
    expect(await r.manager.resume()).toBe(true);
    expect(r.manager.state.me?.id).toBe('u1');
    expect(r.fetch.calls[0]!.init.credentials).toBe('include');
  });

  it('becomes anonymous on 401 without onSignedOut and keeps user storage', async () => {
    storage.setItem('sb.u.draft', 'x');
    const r = rig({ '/auth/refresh': () => json(401, { type: 't', title: 't', status: 401, code: 'refresh_invalid' }) });
    expect(await r.manager.resume()).toBe(false);
    expect(r.manager.state).toEqual({ status: 'anonymous', me: null });
    expect(r.signedOut).toEqual([]);
    expect(storage.getItem('sb.u.draft')).toBe('x');
  });

  it('becomes anonymous when the network fails', async () => {
    const r = rig({
      '/auth/refresh': () => {
        throw new TypeError('fetch failed');
      },
    });
    expect(await r.manager.resume()).toBe(false);
    expect(r.manager.state.status).toBe('anonymous');
    expect(r.signedOut).toEqual([]);
  });

  it('a network failure while signed in keeps the session', async () => {
    let fail = false;
    const r = rig({
      '/auth/refresh': () => {
        if (fail) throw new TypeError('offline');
        return json(200, pair('u1'));
      },
    });
    await r.manager.resume();
    fail = true;
    expect(await r.manager.refresh()).toBe(false);
    expect(r.manager.state.status).toBe('authenticated');
    expect(r.signedOut).toEqual([]);
  });

  it.each([502, 503, 504])('a %i while signed in (deploy in progress) keeps the session', async (status) => {
    let down = false;
    const r = rig({
      '/auth/refresh': () => (down ? json(status, { type: 't', title: 't', status }) : json(200, pair('u1'))),
    });
    await r.manager.resume();
    storage.setItem('sb.u.draft', 'x');
    down = true;
    expect(await r.manager.refresh()).toBe(false);
    expect(r.manager.state.status).toBe('authenticated');
    expect(r.signedOut).toEqual([]);
    expect(storage.getItem('sb.u.draft')).toBe('x');
  });

  it('a 401 while signed in signs out with reason expired and clears sb.u keys only', async () => {
    let revoked = false;
    const r = rig({
      '/auth/refresh': () => (revoked ? json(401, { type: 't', title: 't', status: 401, code: 'refresh_invalid' }) : json(200, pair('u1'))),
    });
    await r.manager.resume();
    storage.setItem('sb.u.draft', 'x');
    storage.setItem('sb.theme', 'dark');
    revoked = true;
    await r.manager.refresh();
    expect(r.signedOut).toEqual(['expired']);
    expect(storage.getItem('sb.u.draft')).toBeNull();
    expect(storage.getItem('sb.theme')).toBe('dark');
  });
});

describe('proactive refresh', () => {
  it('schedules at 80 percent of expires_in', async () => {
    const r = rig({ '/auth/login': () => json(200, pair('u1', 't', 900)) });
    await r.manager.login('a', 'b');
    expect(r.timers.last()!.ms).toBe(720000);
  });

  it('refreshes when the timer fires and reschedules', async () => {
    let n = 0;
    const r = rig({ '/auth/refresh': () => json(200, pair('u1', `t${++n}`, 100)) });
    await r.manager.resume();
    expect(r.timers.scheduled).toHaveLength(1);
    r.timers.scheduled[0]!.fn();
    await settle();
    expect(r.fetch.count('/auth/refresh')).toBe(2);
    expect(r.manager.accessToken).toBe('t2');
    expect(r.timers.scheduled).toHaveLength(2);
    expect(r.timers.scheduled[0]!.cleared).toBe(false);
    expect(r.timers.last()!.ms).toBe(80000);
  });

  it('clears the timer on sign out', async () => {
    const r = rig({ '/auth/login': () => json(200, pair('u1')), '/auth/logout': () => json(204) });
    await r.manager.login('a', 'b');
    await r.manager.logout();
    expect(r.timers.scheduled[0]!.cleared).toBe(true);
  });
});

describe('refresh concurrency', () => {
  it('shares one request between concurrent calls in a tab', async () => {
    const r = rig({
      '/auth/refresh': async () => {
        await settle();
        return json(200, pair('u1'));
      },
    });
    const results = await Promise.all([r.manager.refresh(), r.manager.refresh(), r.manager.refresh()]);
    expect(results).toEqual([true, true, true]);
    expect(r.fetch.count('/auth/refresh')).toBe(1);
  });

  it('serialises refreshes from two managers through the lock', async () => {
    const events: string[] = [];
    const locks = createLocks(events);
    const routes: Record<string, Handler> = {
      '/auth/refresh': async () => {
        events.push('fetch-start');
        await settle();
        events.push('fetch-end');
        return json(200, pair('u1'));
      },
    };
    const a = rig(routes, { locks });
    const b = rig(routes, { locks });
    await Promise.all([a.manager.refresh(), b.manager.refresh()]);
    expect(events).toEqual([
      'start:sb-refresh',
      'fetch-start',
      'fetch-end',
      'end:sb-refresh',
      'start:sb-refresh',
      'fetch-start',
      'fetch-end',
      'end:sb-refresh',
    ]);
  });
});

describe('authorizedFetch', () => {
  async function signedIn(routes: Record<string, Handler>) {
    const r = rig({ '/auth/login': () => json(200, pair('u1', 'old')), ...routes });
    await r.manager.login('a', 'b');
    return r;
  }

  it('adds the bearer token and omits credentials', async () => {
    const r = await signedIn({ '/api/x': () => json(200, { ok: true }) });
    const res = await r.manager.authorizedFetch(`${API}/api/x`);
    expect(res.status).toBe(200);
    const call = r.fetch.calls.find((c) => c.path === '/api/x')!;
    expect(new Headers(call.init.headers).get('Authorization')).toBe('Bearer old');
    expect(call.init.credentials).toBe('omit');
  });

  it('refreshes once on token_expired and replays with the new token', async () => {
    const r = await signedIn({
      '/api/x': ({ init }) =>
        new Headers(init.headers).get('Authorization') === 'Bearer old'
          ? json(401, { type: 't', title: 't', status: 401, code: 'token_expired' })
          : json(200, { ok: true }),
      '/auth/refresh': () => json(200, pair('u1', 'new')),
    });
    const res = await r.manager.authorizedFetch(`${API}/api/x`);
    expect(res.status).toBe(200);
    expect(r.fetch.count('/auth/refresh')).toBe(1);
    const xs = r.fetch.calls.filter((c) => c.path === '/api/x');
    expect(xs).toHaveLength(2);
    expect(new Headers(xs[1]!.init.headers).get('Authorization')).toBe('Bearer new');
  });

  it('returns a second 401 as is without looping', async () => {
    const r = await signedIn({
      '/api/x': () => json(401, { type: 't', title: 't', status: 401, code: 'token_expired' }),
      '/auth/refresh': () => json(200, pair('u1', 'new')),
    });
    const res = await r.manager.authorizedFetch(`${API}/api/x`);
    expect(res.status).toBe(401);
    expect(r.fetch.count('/api/x')).toBe(2);
    expect(r.fetch.count('/auth/refresh')).toBe(1);
  });

  it('does not refresh on a 401 with another code', async () => {
    const r = await signedIn({ '/api/x': () => json(401, { type: 't', title: 't', status: 401, code: 'mfa_required' }) });
    const res = await r.manager.authorizedFetch(`${API}/api/x`);
    expect(res.status).toBe(401);
    expect(r.fetch.count('/auth/refresh')).toBe(0);
  });

  it('refreshes before sending when the token is past expiry', async () => {
    let now = 0;
    const r = rig(
      {
        '/auth/login': () => json(200, pair('u1', 'old', 10)),
        '/auth/refresh': () => json(200, pair('u1', 'fresh', 10)),
        '/api/x': () => json(200),
      },
      { now: () => now },
    );
    await r.manager.login('a', 'b');
    now = 10_000;
    await r.manager.authorizedFetch(`${API}/api/x`);
    const call = r.fetch.calls.find((c) => c.path === '/api/x')!;
    expect(new Headers(call.init.headers).get('Authorization')).toBe('Bearer fresh');
  });
});

describe('cross-tab', () => {
  const routes = (): Record<string, Handler> => ({
    '/auth/login': () => json(200, pair('u1')),
    '/auth/refresh': () => json(200, pair('u1')),
    '/auth/logout': () => json(204),
  });

  it('logout posts /auth/logout, broadcasts and signs the other tab out', async () => {
    const bus = createBus();
    const a = rig(routes(), { channel: bus.create() });
    const b = rig(routes(), { channel: bus.create() });
    await a.manager.login('a', 'b');
    await settle();
    expect(b.manager.state.status).toBe('authenticated');
    await a.manager.logout();
    expect(a.fetch.count('/auth/logout')).toBe(1);
    expect(a.fetch.calls.find((c) => c.path === '/auth/logout')!.init.credentials).toBe('include');
    expect(a.manager.state.status).toBe('anonymous');
    expect(a.signedOut).toEqual(['logout']);
    await settle();
    expect(b.manager.state).toEqual({ status: 'anonymous', me: null });
    expect(b.signedOut).toEqual(['other_tab']);
    expect(b.manager.accessToken).toBeNull();
    expect(b.fetch.count('/auth/logout')).toBe(0);
  });

  it('logout still signs out when the request fails', async () => {
    const bus = createBus();
    const a = rig(
      {
        ...routes(),
        '/auth/logout': () => {
          throw new TypeError('offline');
        },
      },
      { channel: bus.create() },
    );
    await a.manager.login('a', 'b');
    await a.manager.logout();
    expect(a.manager.state.status).toBe('anonymous');
  });

  it('a login broadcast for another user makes the other tab refresh', async () => {
    const bus = createBus();
    let cookieUser = 'u1';
    const shared: Record<string, Handler> = {
      '/auth/login': () => json(200, pair('u2')),
      '/auth/refresh': () => json(200, pair(cookieUser)),
    };
    const a = rig(shared, { channel: bus.create() });
    const b = rig(shared, { channel: bus.create() });
    await b.manager.resume();
    expect(b.manager.state.me?.id).toBe('u1');
    cookieUser = 'u2';
    await a.manager.login('x', 'y');
    await settle();
    expect(b.fetch.count('/auth/refresh')).toBe(2);
    expect(b.manager.state.me?.id).toBe('u2');
  });

  it('a login broadcast for the same user does not refresh', async () => {
    const bus = createBus();
    const a = rig(routes(), { channel: bus.create() });
    const b = rig(routes(), { channel: bus.create() });
    await b.manager.resume();
    await a.manager.login('x', 'y');
    await settle();
    expect(b.fetch.count('/auth/refresh')).toBe(1);
  });

  it('closes its channel on dispose', async () => {
    const bus = createBus();
    const channel = bus.create();
    const a = rig(routes(), { channel });
    a.manager.dispose();
    expect(channel.closed).toBe(true);
  });
});

describe('user storage', () => {
  it('clears only sb.u keys on logout', async () => {
    const r = rig({ '/auth/login': () => json(200, pair('u1')), '/auth/logout': () => json(204) });
    await r.manager.login('a', 'b');
    storage.setItem('sb.u.filters', '1');
    storage.setItem('sb.u.draft', '2');
    storage.setItem('sb.theme', 'dark');
    await r.manager.logout();
    expect([...storage.map.keys()]).toEqual(['sb.theme']);
  });

  it('clears user keys when a different user logs in', async () => {
    let id = 'u1';
    const r = rig({ '/auth/login': () => json(200, pair(id)) });
    await r.manager.login('a', 'b');
    storage.setItem('sb.u.draft', '1');
    storage.setItem('sb.theme', 'dark');
    id = 'u2';
    await r.manager.login('c', 'd');
    expect([...storage.map.keys()]).toEqual(['sb.theme']);
  });

  it('an anonymous resume failure does not clear them', async () => {
    storage.setItem('sb.u.filters', '1');
    storage.setItem('sb.theme', 'dark');
    const r = rig({ '/auth/refresh': () => json(401, { type: 't', title: 't', status: 401, code: 'refresh_invalid' }) });
    await r.manager.resume();
    expect(storage.getItem('sb.u.filters')).toBe('1');
    expect(storage.getItem('sb.theme')).toBe('dark');
  });
});

describe('register', () => {
  it('registers, revokes the body refresh token, logs in as web and returns recovery codes', async () => {
    const order: string[] = [];
    const r = rig({
      '/auth/register': () => {
        order.push('register');
        return json(201, { ...pair('u9', 'reg-token', 900, 'rt-123'), recovery_codes: ['AAAA-1', 'BBBB-2'] });
      },
      '/auth/logout': () => {
        order.push('logout');
        return json(204);
      },
      '/auth/login': () => {
        order.push('login');
        return json(200, pair('u9', 'web-token'));
      },
    });
    const codes = await r.manager.register({
      pseudonym: 'nouveau',
      first_name: 'Nina',
      last_name: 'Moreau',
      email: 'nina@example.test',
      password: 'motdepasse-long',
      accepted_privacy_policy_version: '1',
      accepted_terms_version: '1',
    });
    expect(codes).toEqual(['AAAA-1', 'BBBB-2']);
    expect(order).toEqual(['register', 'logout', 'login']);
    const logout = r.fetch.calls.find((c) => c.path === '/auth/logout')!;
    expect(logout.body).toEqual({ refresh_token: 'rt-123' });
    expect((logout.init.headers as Record<string, string>)['Content-Type']).toBe('application/json');
    const login = r.fetch.calls.find((c) => c.path === '/auth/login')!;
    expect(login.body).toEqual({ login: 'nouveau', password: 'motdepasse-long', session: 'web', remember: false });
    expect(r.manager.accessToken).toBe('web-token');
    expect(r.manager.state.status).toBe('authenticated');
  });

  it('skips the revoke when there is no refresh token and survives a revoke failure', async () => {
    const r = rig({
      '/auth/register': () => json(201, { ...pair('u9'), recovery_codes: ['C'] }),
      '/auth/login': () => json(200, pair('u9')),
    });
    await r.manager.register({ pseudonym: 'n', password: 'p', first_name: 'N', last_name: 'M', email: 'n@example.test', accepted_privacy_policy_version: '1', accepted_terms_version: '1' });
    expect(r.fetch.count('/auth/logout')).toBe(0);

    const r2 = rig({
      '/auth/register': () => json(201, { ...pair('u9', 't', 900, 'rt'), recovery_codes: ['C'] }),
      '/auth/logout': () => json(500, { type: 't', title: 't', status: 500, code: 'internal' }),
      '/auth/login': () => json(200, pair('u9')),
    });
    expect(
      await r2.manager.register({ pseudonym: 'n', password: 'p', first_name: 'N', last_name: 'M', email: 'n@example.test', accepted_privacy_policy_version: '1', accepted_terms_version: '1' }),
    ).toEqual(['C']);
    expect(r2.manager.state.status).toBe('authenticated');
  });
});

describe('gateFor', () => {
  it('returns null without a user', () => {
    expect(gateFor(null)).toBeNull();
  });

  it('returns null for a plain active user', () => {
    expect(gateFor(makeMe())).toBeNull();
  });

  it('orders deletion > consent > terms > pending', () => {
    const all = makeMe('u', { deletion_due_at: '2026-02-01T00:00:00Z', consent_required: true, terms_required: true, status: 'pending' });
    expect(gateFor(all)).toBe('deletion');
    expect(gateFor({ ...all, deletion_due_at: null })).toBe('consent');
    expect(gateFor({ ...all, deletion_due_at: null, consent_required: false })).toBe('terms');
    expect(gateFor({ ...all, deletion_due_at: null, consent_required: false, terms_required: false })).toBe('pending');
    expect(gateFor(makeMe('u1', { status: 'rejected', status_reason: 'Carte illisible' }))).toBe('rejected');
  });
});

describe('reloadMe', () => {
  it('returns null without a token and loads /me with the bearer when signed in', async () => {
    const r = rig({
      '/auth/login': () => json(200, pair('u1', 'tk')),
      '/me': () => json(200, makeMe('u1', { display_name: 'Alice' })),
    });
    expect(await r.manager.reloadMe()).toBeNull();
    await r.manager.login('a', 'b');
    const me = await r.manager.reloadMe();
    expect(me?.display_name).toBe('Alice');
    const call = r.fetch.calls.find((c) => c.path === '/me')!;
    expect((call.init.headers as Record<string, string>).Authorization).toBe('Bearer tk');
  });
});

describe('resubmit', () => {
  it('posts the corrected registration with the bearer and adopts the pending account', async () => {
    const r = rig({
      '/auth/login': () => json(200, pair('u1', 'tk')),
      '/me/registration': () => json(200, makeMe('u1', { status: 'pending', first_name: 'Lou' })),
    });
    await r.manager.login('a', 'b');
    const me = await r.manager.resubmit({ first_name: 'Lou', last_name: 'Martin', email: 'lou@example.test', display_name: null, registration_note: null });
    expect(me.status).toBe('pending');
    expect(r.manager.state.me?.status).toBe('pending');
    const call = r.fetch.calls.find((c) => c.path === '/me/registration')!;
    expect(call.init.method).toBe('POST');
    expect((call.init.headers as Record<string, string>).Authorization).toBe('Bearer tk');
    expect(JSON.parse(String(call.init.body))).toMatchObject({ email: 'lou@example.test', last_name: 'Martin' });
  });
});

describe('expiry with unsaved work', () => {
  const expired = () => json(401, { code: 'refresh_invalid', title: 'x', status: 401 });

  function dirtyRig(dirty: { value: boolean }, routes: Record<string, Handler>) {
    return rig(routes, { hasUnsavedWork: () => dirty.value });
  }

  it('keeps the session screen and replays the pending request once after a new login', async () => {
    const dirty = { value: true };
    let tokenSeen: string[] = [];
    const r = dirtyRig(dirty, {
      '/auth/login': () => json(200, pair('u1', 'fresh', 900)),
      '/auth/refresh': ({ index }) => (index === 0 ? json(200, pair('u1', 'first', 1)) : expired()),
      '/observations': ({ init }) => {
        tokenSeen.push(new Headers(init.headers).get('Authorization') ?? '');
        return tokenSeen.length === 1 ? json(401, { code: 'token_expired', title: 't', status: 401 }) : json(201, { id: 'o1' });
      },
    });
    await r.manager.resume();
    const sending = r.manager.authorizedFetch(`${API}/observations`, { method: 'POST', body: '{}' });
    await settle();
    expect(r.manager.reauthPending).toBe(true);
    expect(r.manager.state.status).toBe('authenticated');
    expect(r.signedOut).toEqual([]);
    await r.manager.reauthLogin('pseudo-u1', 'pw', true);
    const response = await sending;
    expect(response.status).toBe(201);
    expect(tokenSeen).toEqual(['Bearer first', 'Bearer fresh']);
    expect(r.manager.reauthPending).toBe(false);
    expect(r.fetch.count('/observations')).toBe(2);
  });

  it('opens the re-login for a clean form whose save is in flight, and replays the save once', async () => {
    let saving = false;
    const off = registerUnsaved(() => false, () => saving);
    const seen: string[] = [];
    const r = rig(
      {
        '/auth/login': () => json(200, pair('u1', 'fresh', 900)),
        '/auth/refresh': ({ index }) => (index === 0 ? json(200, pair('u1', 'first', 1)) : expired()),
        '/observations': ({ init }) => {
          seen.push(new Headers(init.headers).get('Authorization') ?? '');
          return seen.length === 1 ? json(401, { code: 'token_expired', title: 't', status: 401 }) : json(201, { id: 'o1' });
        },
      },
      { hasUnsavedWork },
    );
    await r.manager.resume();
    saving = true;
    const sending = r.manager.authorizedFetch(`${API}/observations`, { method: 'POST', body: '{}' });
    await settle();
    expect(r.manager.reauthPending).toBe(true);
    expect(r.signedOut).toEqual([]);
    await r.manager.reauthLogin('pseudo-u1', 'pw', true);
    expect((await sending).status).toBe(201);
    expect(r.fetch.count('/observations')).toBe(2);
    expect(seen).toEqual(['Bearer first', 'Bearer fresh']);
    off();
  });

  it('signs out when a finished save left nothing dirty or in flight', async () => {
    const off = registerUnsaved(() => false, () => false);
    const r = rig(
      {
        '/auth/refresh': ({ index }) => (index === 0 ? json(200, pair('u1', 'first', 1)) : expired()),
        '/observations': () => json(401, { code: 'token_expired', title: 't', status: 401 }),
      },
      { hasUnsavedWork },
    );
    await r.manager.resume();
    await r.manager.authorizedFetch(`${API}/observations`);
    expect(r.signedOut).toEqual(['expired']);
    off();
  });

  it('signs out as before when nothing is unsaved', async () => {
    const r = dirtyRig({ value: false }, {
      '/auth/refresh': ({ index }) => (index === 0 ? json(200, pair('u1', 'first', 1)) : expired()),
      '/observations': () => json(401, { code: 'token_expired', title: 't', status: 401 }),
    });
    await r.manager.resume();
    const response = await r.manager.authorizedFetch(`${API}/observations`);
    expect(response.status).toBe(401);
    expect(r.manager.state.status).toBe('anonymous');
    expect(r.signedOut).toEqual(['expired']);
  });

  it('refuses a login as another account and keeps waiting', async () => {
    const r = dirtyRig({ value: true }, {
      '/auth/login': () => json(200, pair('u2', 'other')),
      '/auth/logout': () => json(204),
      '/auth/refresh': ({ index }) => (index === 0 ? json(200, pair('u1', 'first', 1)) : expired()),
      '/batch': () => json(401, { code: 'token_expired', title: 't', status: 401 }),
    });
    await r.manager.resume();
    void r.manager.authorizedFetch(`${API}/batch`, { method: 'POST' });
    await settle();
    await expect(r.manager.reauthLogin('pseudo-u2', 'pw')).rejects.toMatchObject({ status: 403 });
    expect(r.manager.reauthPending).toBe(true);
    expect(r.manager.state.me?.id).toBe('u1');
  });

  it('gives up cleanly when the user cancels: the pending request gets a 401 and the session ends', async () => {
    const r = dirtyRig({ value: true }, {
      '/auth/refresh': ({ index }) => (index === 0 ? json(200, pair('u1', 'first', 1)) : expired()),
      '/batch': () => json(401, { code: 'token_expired', title: 't', status: 401 }),
    });
    await r.manager.resume();
    const sending = r.manager.authorizedFetch(`${API}/batch`, { method: 'POST' });
    await settle();
    r.manager.cancelReauth();
    expect((await sending).status).toBe(401);
    expect(r.manager.state.status).toBe('anonymous');
    expect(r.signedOut).toEqual(['expired']);
  });
});

describe('grade refusal', () => {
  const refusal = () => json(403, { type: 't', title: 't', status: 403, code: 'grade_insufficient', required_grade: 'confirmed_observer' });

  it('keeps the login refusal readable by the page and adopts no session', async () => {
    const r = rig({ '/auth/login': refusal });
    await expect(r.manager.login('terrain', 'pw')).rejects.toMatchObject({ status: 403, code: 'grade_insufficient', problem: { required_grade: 'confirmed_observer' } });
    expect(r.manager.state.status).toBe('unknown');
    expect(r.manager.accessToken).toBeNull();
  });

  it('signs out locally when a call answers grade_insufficient for the site', async () => {
    storage.setItem('sb.u.draft', 'x');
    const r = rig({ '/auth/login': () => json(200, pair('u1', 'old')), '/api/x': refusal });
    await r.manager.login('a', 'b');
    const res = await r.manager.authorizedFetch(`${API}/api/x`);
    expect(res.status).toBe(403);
    expect(r.manager.state).toEqual({ status: 'anonymous', me: null });
    expect(r.manager.accessToken).toBeNull();
    expect(r.signedOut).toEqual(['grade_refused']);
    expect(storage.getItem('sb.u.draft')).toBeNull();
    expect(r.fetch.calls.some((c) => c.path === '/auth/logout')).toBe(false);
  });

  it('keeps the session when the missing grade is a higher one', async () => {
    const r = rig({
      '/auth/login': () => json(200, pair('u1', 'old')),
      '/api/x': () => json(403, { type: 't', title: 't', status: 403, code: 'grade_insufficient', required_grade: 'data_manager' }),
    });
    await r.manager.login('a', 'b');
    const res = await r.manager.authorizedFetch(`${API}/api/x`);
    expect(res.status).toBe(403);
    expect(r.manager.state.status).toBe('authenticated');
    expect(r.signedOut).toEqual([]);
  });

  it('signs out with the grade reason when a refresh is refused, even at startup', async () => {
    const r = rig({ '/auth/refresh': refusal });
    expect(await r.manager.resume()).toBe(false);
    expect(r.manager.state).toEqual({ status: 'anonymous', me: null });
    expect(r.signedOut).toEqual(['grade_refused']);
  });
});
