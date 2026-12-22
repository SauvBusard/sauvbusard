import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { baselineOf, byarBounds, disjoint, effortIndex, relativeChange, round, studentFromMoments, studentFromValues, tQuantile, wilson } from './stats';

const expected = JSON.parse(readFileSync(resolve(__dirname, '../../../../qa/seed/expected.json'), 'utf8'));

describe('wilson against expected.json', () => {
  it('reproduces the success rates and brackets them', () => {
    for (const year of ['y2024', 'y2025', 'y2026']) {
      for (const h of expected.habitats[year] as { nests_success: number; nests_failed: number; success_rate: number | null }[]) {
        const n = h.nests_success + h.nests_failed;
        const w = wilson(h.nests_success, n);
        if (h.success_rate === null) {
          expect(w.rate).toBeNull();
          continue;
        }
        expect(round(w.rate, 3)).toBe(h.success_rate);
        expect(w.low!).toBeLessThanOrEqual(w.rate!);
        expect(w.high!).toBeGreaterThanOrEqual(w.rate!);
        expect(w.low!).toBeGreaterThanOrEqual(0);
        expect(w.high!).toBeLessThanOrEqual(1);
      }
    }
  });

  it('matches known reference values', () => {
    const a = wilson(6, 9);
    expect([round(a.low, 3), round(a.high, 3)]).toEqual([0.354, 0.879]);
    const b = wilson(0, 5);
    expect(b.low).toBe(0);
    expect(round(b.high, 3)).toBe(0.434);
  });

  it('narrows with the sample size', () => {
    const small = wilson(8, 10);
    const large = wilson(80, 100);
    expect(large.high! - large.low!).toBeLessThan(small.high! - small.low!);
  });
});

describe('student', () => {
  it('uses the t quantiles of the table', () => {
    expect(tQuantile(4)).toBe(2.776);
    expect(tQuantile(9)).toBe(2.262);
    expect(tQuantile(1000)).toBeLessThan(1.99);
  });

  it('gives no interval below five nests', () => {
    expect(studentFromValues([1, 2, 3, 4]).low).toBeNull();
    expect(studentFromValues([1, 2, 3, 4]).mean).toBe(2.5);
  });

  it('computes mean and interval from moments', () => {
    const v = [2, 3, 3, 4, 5, 3];
    const direct = studentFromValues(v);
    const m = studentFromMoments(v.length, 20, v.reduce((a, b) => a + b * b, 0));
    expect(m.mean).toBeCloseTo(direct.mean!, 9);
    expect(m.low).toBeCloseTo(direct.low!, 9);
    expect(round(m.low, 2)).toBe(2.25);
    expect(round(m.high, 2)).toBe(4.42);
  });
});

describe('poisson index (Byar)', () => {
  it('brackets the rate and handles zero', () => {
    const e = effortIndex(20, 50);
    expect(e.value).toBe(40);
    expect(e.low!).toBeLessThan(40);
    expect(e.high!).toBeGreaterThan(40);
    expect(byarBounds(0).low).toBe(0);
    expect(effortIndex(3, 0).value).toBeNull();
  });

  it('matches exact Poisson limits for k = 10 within one percent', () => {
    const b = byarBounds(10);
    expect(Math.abs(b.low - 4.795) / 4.795).toBeLessThan(0.01);
    expect(Math.abs(b.high - 18.39) / 18.39).toBeLessThan(0.01);
  });
});

describe('interannual comparison helpers', () => {
  it('averages the three previous seasons present', () => {
    const by = new Map([[2023, 6], [2024, 10], [2026, 12]]);
    expect(baselineOf(by, 2026).mean).toBe(8);
    expect(baselineOf(by, 2026).years).toEqual([2023, 2024]);
    expect(baselineOf(by, 2023).mean).toBeNull();
  });

  it('computes relative change and disjoint intervals', () => {
    expect(relativeChange(12, 8)).toBe(0.5);
    expect(relativeChange(1, 0)).toBeNull();
    expect(disjoint({ low: 0.1, high: 0.3 }, { low: 0.5, high: 0.9 })).toBe(true);
    expect(disjoint({ low: 0.1, high: 0.6 }, { low: 0.5, high: 0.9 })).toBe(false);
    expect(disjoint({ low: null, high: null }, { low: 0.5, high: 0.9 })).toBe(false);
  });
});
