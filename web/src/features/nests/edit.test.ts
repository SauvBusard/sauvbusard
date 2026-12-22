import { describe, expect, it } from 'vitest';
import { interpret, inverse, pickChanged } from './edit';

describe('batch outcome', () => {
  it('reads a success with the stored record', () => {
    expect(interpret({ index: 0, id: 'a', status: 'applied', record: { updated_at: 'x' } })).toEqual({ ok: true, record: { updated_at: 'x' } });
  });
  it('reads a stale result with the current version', () => {
    expect(interpret({ index: 0, id: 'a', status: 'stale', record: { count: 7 } })).toEqual({ ok: false, stale: { count: 7 } });
  });
  it('maps refusals to a French message', () => {
    expect(interpret({ index: 0, id: 'a', status: 'forbidden', error: { code: 'forbidden' } }).message).toContain('droit');
  });
});

describe('change helpers', () => {
  it('builds the inverse of a change', () => {
    expect(inverse({ weight_g: 250, sex: 'male' }, ['weight_g'])).toEqual({ weight_g: 250 });
  });
  it('keeps changed fields only', () => {
    expect(pickChanged({ a: 1, b: null }, { a: 1, b: 2, c: undefined })).toEqual({ b: 2 });
  });
});
