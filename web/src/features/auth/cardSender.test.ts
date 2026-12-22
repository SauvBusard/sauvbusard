import { describe, expect, it, vi } from 'vitest';
import { hasUnsavedWork } from '../../lib/session/unsaved';
import { ApiError } from '../../lib/session/problem';
import { CardSender, type Uploader } from './cardSender.svelte';

const CARD = { state: 'submitted', submitted_at: 'x', resubmit_reason: null, requested_at: null, verified_at: null } as const;
const bytes = new Uint8Array([0xff, 0xd8]);

function setup(upload: Uploader) {
  const guards = { on: 0, off: 0 };
  const sender = new CardSender(upload, () => {
    guards.on++;
    return () => guards.off++;
  });
  return { sender, guards };
}

describe('CardSender', () => {
  it('sends, reports progress, succeeds and releases the guards', async () => {
    const { sender, guards } = setup(async (_b, progress) => {
      progress(0.4);
      return CARD;
    });
    const result = await sender.send(bytes);
    expect(result).toEqual(CARD);
    expect(sender.state).toEqual({ phase: 'done' });
    expect(guards).toEqual({ on: 1, off: 1 });
    expect(hasUnsavedWork()).toBe(false);
  });

  it('counts as work in flight while uploading, and only then', async () => {
    let release!: (c: typeof CARD) => void;
    const { sender } = setup(() => new Promise((r) => (release = r)));
    const pending = sender.send(bytes);
    expect(sender.busy).toBe(true);
    expect(hasUnsavedWork()).toBe(true);
    release(CARD);
    await pending;
    expect(hasUnsavedWork()).toBe(false);
  });

  it('ignores a second send while busy', async () => {
    let release!: (c: typeof CARD) => void;
    const upload = vi.fn(() => new Promise<typeof CARD>((r) => (release = r)));
    const { sender } = setup(upload);
    const first = sender.send(bytes);
    expect(await sender.send(bytes)).toBeNull();
    release(CARD);
    await first;
    expect(upload).toHaveBeenCalledTimes(1);
  });

  it('fails with the French message, then retries the same bytes', async () => {
    const upload = vi
      .fn<Uploader>()
      .mockRejectedValueOnce(new ApiError(429, { type: '', title: '', status: 429, code: 'rate_limited' }))
      .mockResolvedValueOnce(CARD);
    const { sender } = setup(upload);
    expect(await sender.send(bytes)).toBeNull();
    expect(sender.state).toEqual({ phase: 'failed', message: 'Trop d’envois rapprochés. Réessayez dans quelques minutes.' });
    expect(sender.canRetry).toBe(true);
    expect(await sender.retry()).toEqual(CARD);
    expect(sender.state).toEqual({ phase: 'done' });
    const sent = upload.mock.calls.map((c) => c[0] as Blob);
    expect(sent[1]).toBe(sent[0]);
    expect(sender.canRetry).toBe(false);
  });

  it('turns a network error into the offline message', async () => {
    const { sender } = setup(async () => {
      throw new ApiError(0, null);
    });
    await sender.send(bytes);
    expect(sender.message).toBe('Pas de connexion au serveur. Réessayez quand le réseau revient.');
  });

  it('an abort goes back to idle without an error', async () => {
    const { sender } = setup((_b, _p, signal) => new Promise((_, reject) => signal?.addEventListener('abort', () => reject(new DOMException('x', 'AbortError')))));
    const pending = sender.send(bytes);
    sender.abort();
    await pending;
    expect(sender.state).toEqual({ phase: 'idle' });
    expect(hasUnsavedWork()).toBe(false);
  });

  it('reset after a failure forgets the bytes', async () => {
    const { sender } = setup(async () => {
      throw new ApiError(0, null);
    });
    await sender.send(bytes);
    sender.reset();
    expect(sender.state).toEqual({ phase: 'idle' });
    expect(sender.canRetry).toBe(false);
  });
});
