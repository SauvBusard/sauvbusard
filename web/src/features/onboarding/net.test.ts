import { afterEach, describe, expect, it, vi } from 'vitest';
import { apiPath, blocks, createdRecord, installNet, PRACTICE_CODE } from './net';

const origin = 'https://site.example.test';

describe('garde du mode entraînement', () => {
  it('reconnaît les chemins de l’API, relatifs ou absolus', () => {
    expect(apiPath('/api/v1/observations', '/api/v1', origin)).toBe('/observations');
    expect(apiPath('https://api.example.test/api/v1/nests/1', 'https://api.example.test/api/v1/', origin)).toBe('/nests/1');
    expect(apiPath('/sample-snapshot/x.parquet', '/api/v1', origin)).toBeNull();
    expect(apiPath('https://autre.example.test/api/v1/observations', '/api/v1', origin)).toBeNull();
  });

  it('bloque toute écriture vers l’API sauf la session, jamais une lecture', () => {
    for (const m of ['POST', 'PUT', 'PATCH', 'DELETE', 'post']) expect(blocks(m, '/observations')).toBe(true);
    expect(blocks('GET', '/observations')).toBe(false);
    expect(blocks(undefined, '/observations')).toBe(false);
    expect(blocks('POST', '/auth/refresh')).toBe(false);
    expect(blocks('POST', null)).toBe(false);
  });

  it('repère la création réussie d’une observation ou d’un nid', () => {
    expect(createdRecord('POST', '/observations', 201)).toBe(true);
    expect(createdRecord('POST', '/nests', 200)).toBe(true);
    expect(createdRecord('PUT', '/observations', 200)).toBe(false);
    expect(createdRecord('POST', '/observations', 422)).toBe(false);
    expect(createdRecord('POST', '/observations/1/votes', 201)).toBe(false);
  });
});

describe('installNet', () => {
  afterEach(() => vi.unstubAllGlobals());

  it('répond localement en exercice sans toucher le réseau, puis se retire', async () => {
    const real = vi.fn<typeof fetch>(async () => new Response('{}', { status: 201 }));
    const win: { fetch: typeof fetch; location: { origin: string } } = { fetch: real, location: { origin } };
    vi.stubGlobal('window', win);
    let practice = true;
    const created = vi.fn();
    const uninstall = installNet('/api/v1', { practice: () => practice, onCreated: created });
    const blocked = await win.fetch('/api/v1/observations', { method: 'POST', body: '{}' });
    expect(blocked.status).toBe(409);
    expect((await blocked.json()).code).toBe(PRACTICE_CODE);
    expect(real).not.toHaveBeenCalled();
    await win.fetch('/api/v1/observations');
    expect(real).toHaveBeenCalledTimes(1);
    practice = false;
    await win.fetch('/api/v1/observations', { method: 'POST', body: '{}' });
    expect(real).toHaveBeenCalledTimes(2);
    expect(created).toHaveBeenCalledTimes(1);
    uninstall();
    expect(win.fetch).toBe(real);
  });
});
