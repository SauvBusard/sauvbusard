import { describe, expect, it } from 'vitest';
import { lightboxItems, posterUrl } from './refs';

const photo = { id: 'p1', width: 800, height: 600, url_thumb: '/api/v1/photos/p1?size=thumb', url_full: '/api/v1/photos/p1?size=full' };
const video = { id: 'v1', duration_ms: 12_000, url_poster_thumb: '/api/v1/videos/v1/poster?size=thumb' };

describe('lightboxItems', () => {
  it('lists photos then videos with the parent', () => {
    const items = lightboxItems([photo], [video], { parent: { type: 'observation', id: 'o1' }, title: 'Busard cendré', authorId: 'u1', meId: 'u1' });
    expect(items.map((i) => [i.kind, i.id])).toEqual([
      ['photo', 'p1'],
      ['video', 'v1'],
    ]);
    expect(items[0]!.mine).toBe(true);
    expect(items[0]!.parent).toEqual({ type: 'observation', id: 'o1' });
    expect(items[1]!.fullUrl).toBe('/api/v1/videos/v1/poster');
  });

  it('is not mine for another author or an anonymous viewer', () => {
    expect(lightboxItems([photo], [], { parent: { type: 'nest', id: 'n1' }, authorId: 'u2', meId: 'u1' })[0]!.mine).toBe(false);
    expect(lightboxItems([photo], [], { parent: { type: 'nest', id: 'n1' }, authorId: null, meId: null })[0]!.mine).toBe(false);
  });

  it('strips the thumb size from poster urls', () => {
    expect(posterUrl('/x/poster?size=thumb')).toBe('/x/poster');
    expect(posterUrl('/x/poster')).toBe('/x/poster');
  });
});
