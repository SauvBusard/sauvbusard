import { describe, expect, it, vi } from 'vitest';
import { ApiError } from '../../lib/session/problem';
import { CardImage, type BlobUrls } from './cardImage.svelte';

function urls() {
  let n = 0;
  const created: string[] = [];
  const revoked: string[] = [];
  const impl: BlobUrls = {
    create: () => {
      const u = `blob:card-${++n}`;
      created.push(u);
      return u;
    },
    revoke: (u) => revoked.push(u),
  };
  return { impl, created, revoked };
}

const blob = () => new Blob(['x'], { type: 'image/jpeg' });

describe('CardImage blob URL lifecycle', () => {
  it('creates a blob URL, never an API URL, and revokes it on release', async () => {
    const u = urls();
    const fetcher = vi.fn(async () => blob());
    const image = new CardImage(u.impl, fetcher);
    await image.load('/admin/users/1/membership-card');
    expect(fetcher).toHaveBeenCalledWith('/admin/users/1/membership-card', expect.any(AbortSignal));
    expect(image.url).toBe('blob:card-1');
    expect(image.url).not.toContain('/api');
    image.release();
    expect(u.revoked).toEqual(['blob:card-1']);
    expect(image.url).toBeNull();
  });

  it('revokes the previous URL when another card is loaded', async () => {
    const u = urls();
    const image = new CardImage(u.impl, async () => blob());
    await image.load('/a');
    await image.load('/b');
    expect(u.created).toEqual(['blob:card-1', 'blob:card-2']);
    expect(u.revoked).toEqual(['blob:card-1']);
    image.release();
    expect(u.revoked).toEqual(['blob:card-1', 'blob:card-2']);
  });

  it('releasing twice revokes once', async () => {
    const u = urls();
    const image = new CardImage(u.impl, async () => blob());
    await image.load('/a');
    image.release();
    image.release();
    expect(u.revoked).toHaveLength(1);
  });

  it('never creates a URL for a load that was released while in flight', async () => {
    const u = urls();
    let finish!: (b: Blob) => void;
    const image = new CardImage(u.impl, () => new Promise<Blob>((r) => (finish = r)));
    const pending = image.load('/a');
    expect(image.loading).toBe(true);
    image.release();
    finish(blob());
    await pending;
    expect(u.created).toEqual([]);
    expect(image.url).toBeNull();
    expect(image.loading).toBe(false);
  });

  it('keeps the error and creates nothing on a 404', async () => {
    const u = urls();
    const image = new CardImage(u.impl, async () => {
      throw new ApiError(404, null);
    });
    await image.load('/a');
    expect(image.error?.status).toBe(404);
    expect(image.url).toBeNull();
    expect(u.created).toEqual([]);
  });

  it('spies on URL.revokeObjectURL with the default implementation', async () => {
    const create = vi.spyOn(URL, 'createObjectURL').mockReturnValue('blob:real');
    const revoke = vi.spyOn(URL, 'revokeObjectURL').mockImplementation(() => undefined);
    const image = new CardImage(undefined, async () => blob());
    await image.load('/a');
    image.release();
    expect(create).toHaveBeenCalledTimes(1);
    expect(revoke).toHaveBeenCalledWith('blob:real');
    create.mockRestore();
    revoke.mockRestore();
  });
});
