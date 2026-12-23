import { describe, expect, it } from 'vitest';
import { normalizeNest } from './normalize';

describe('normalizeNest', () => {
  it('accepts the summary projection', () => {
    const n = normalizeNest({ id: 'a', national_code: '26CP54528A', photo_count: 2, visit_count: 3, updated_at: 'x' });
    expect(n).toMatchObject({ national_code: '26CP54528A', photo_count: 2, visit_count: 3 });
  });
  it('falls back to a full record', () => {
    const n = normalizeNest({ id: 'a', photos: [1, 2, 3], visits: [1], updated_at: 'x' });
    expect(n).toMatchObject({ photo_count: 3, visit_count: 1 });
  });
  it('keeps the locating fields the server sent to an approved member', () => {
    const n = normalizeNest({ id: 'a', national_code: '26CP', lieu_dit: 'Le Grand Champ', commune_insee: '54528', local_code: 'A-01', lat: 48.68321, lon: 5.89457, updated_at: 'x' });
    expect(n).toMatchObject({ national_code: '26CP', lieu_dit: 'Le Grand Champ', commune_insee: '54528', local_code: 'A-01', lat: 48.68321, lon: 5.89457 });
  });
});
