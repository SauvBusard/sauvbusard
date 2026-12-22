import { describe, expect, it } from 'vitest';
import { normalizeNest } from './normalize';

describe('normalizeNest', () => {
  it('accepts the summary projection', () => {
    const n = normalizeNest({ id: 'a', location_precision: 'exact', national_code: '26CP54528A', photo_count: 2, visit_count: 3, updated_at: 'x' });
    expect(n).toMatchObject({ national_code: '26CP54528A', photo_count: 2, visit_count: 3 });
  });
  it('falls back to a full record', () => {
    const n = normalizeNest({ id: 'a', location_precision: 'exact', photos: [1, 2, 3], visits: [1], updated_at: 'x' });
    expect(n).toMatchObject({ photo_count: 3, visit_count: 1 });
  });
  it('drops locating fields of a blurred nest even if the server sent them', () => {
    const n = normalizeNest({ id: 'a', location_precision: 'blurred', national_code: '26CP', lieu_dit: 'x', commune_insee: '1', local_code: 'l', updated_at: 'x' });
    expect(n).toMatchObject({ national_code: null, lieu_dit: null, commune_insee: null, local_code: null });
  });
});
