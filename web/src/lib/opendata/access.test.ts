import { describe, expect, it } from 'vitest';
import { messageOf, snapshotFetch, SnapshotAccessError } from './access';

const url = new URL('https://api.test/snapshot/manifest.json');
const reply = (status: number, body?: unknown) => async () =>
  new Response(body === undefined ? null : JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });

async function kind(fetcher: () => Promise<Response>) {
  try {
    await snapshotFetch(url, 'manifest.json', false, fetcher);
  } catch (e) {
    return e instanceof SnapshotAccessError ? e.kind : 'other';
  }
  return 'ok';
}

describe('snapshotFetch', () => {
  it('returns successful responses', async () => {
    expect(await kind(reply(200, {}))).toBe('ok');
  });

  it('maps 401 to unauthenticated', async () => {
    expect(await kind(reply(401, { code: 'unauthenticated' }))).toBe('unauthenticated');
  });

  it('maps account_not_active to inactive and other 403 to unavailable', async () => {
    expect(await kind(reply(403, { code: 'account_not_active' }))).toBe('inactive');
    expect(await kind(reply(403, { code: 'forbidden' }))).toBe('unavailable');
    expect(await kind(reply(403))).toBe('unavailable');
  });

  it('maps network failures to offline and server errors to unavailable', async () => {
    expect(
      await kind(async () => {
        throw new TypeError('Failed to fetch');
      }),
    ).toBe('offline');
    expect(await kind(reply(503))).toBe('unavailable');
  });

  it('always revalidates and never sends cookies', async () => {
    let seen: RequestInit | undefined;
    await snapshotFetch(url, 'manifest.json', false, async (_u, init) => {
      seen = init;
      return new Response('{}');
    });
    expect(seen).toMatchObject({ cache: 'no-cache', credentials: 'omit' });
    await snapshotFetch(url, 'manifest.json', true, async (_u, init) => {
      seen = init;
      return new Response('{}');
    });
    expect(seen?.cache).toBe('reload');
  });

  it('gives a French message per failure', () => {
    expect(messageOf(new SnapshotAccessError('inactive', 'x'))).toMatch(/inscrits et validés/);
    expect(messageOf(new SnapshotAccessError('offline', 'x'))).toMatch(/Connexion impossible/);
    expect(messageOf(new Error('boom'))).toMatch(/indisponible/);
  });
});
