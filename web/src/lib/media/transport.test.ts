import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

const holder = vi.hoisted(() => ({ fetch: null as null | ((input: string, init?: RequestInit) => Promise<Response>) }));

vi.mock('../session/index.svelte', () => ({
  authorizedFetch: (input: string, init?: RequestInit) => holder.fetch!(input, init),
}));

import { putVideoChunks } from './transport';

const record = (status: string, received: number) =>
  new Response(JSON.stringify({ id: 'v1', status, received_bytes: received }), { status: 200, headers: { 'Content-Type': 'application/json' } });

beforeEach(() => {
  vi.stubGlobal('window', { location: { origin: 'http://site.test' } });
});

afterEach(() => {
  vi.unstubAllGlobals();
  holder.fetch = null;
});

describe('putVideoChunks', () => {
  it('resends the last chunk when every byte is already stored so the server can finalise', async () => {
    const ranges: string[] = [];
    holder.fetch = async (_url, init) => {
      ranges.push((init!.headers as Record<string, string>)['Content-Range']!);
      return record('ready', 10);
    };
    const result = await putVideoChunks('v1', new Blob([new Uint8Array(10)]), 10, 4, () => {});
    expect(ranges).toEqual(['bytes 8-9/10']);
    expect(result.status).toBe('ready');
  });

  it('keeps resuming from the stored offset otherwise', async () => {
    const ranges: string[] = [];
    holder.fetch = async (_url, init) => {
      const range = (init!.headers as Record<string, string>)['Content-Range']!;
      ranges.push(range);
      const end = Number(/-(\d+)\//.exec(range)![1]) + 1;
      return record(end === 10 ? 'ready' : 'uploading', end);
    };
    await putVideoChunks('v1', new Blob([new Uint8Array(10)]), 4, 4, () => {});
    expect(ranges).toEqual(['bytes 4-7/10', 'bytes 8-9/10']);
  });
});
