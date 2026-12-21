import { describe, expect, it } from 'vitest';
import { percent, round, wilson } from './stats';

describe('wilson', () => {
  it('returns nulls for an empty sample', () => {
    expect(wilson(0, 0)).toEqual({ rate: null, low: null, high: null });
  });

  it('matches the reference interval for 8 of 10', () => {
    const w = wilson(8, 10);
    expect(w.rate).toBe(0.8);
    expect(round(w.low, 2)).toBe(0.49);
    expect(round(w.high, 2)).toBe(0.94);
  });

  it('stays within [0, 1]', () => {
    const w = wilson(5, 5);
    expect(w.high).toBeLessThanOrEqual(1);
    expect(w.low).toBeGreaterThan(0.5);
  });

  it('formats percentages', () => {
    expect(percent(0.456)).toBe('46 %');
    expect(percent(null)).toBe('-');
  });
});
