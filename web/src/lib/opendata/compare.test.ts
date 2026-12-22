import { describe, expect, it } from 'vitest';
import { compareZone, toneOf, type NestYear } from './compare';

const y = (year: number, nests: number, successes: number, finished: number, fledged: number): NestYear => ({ year, nests, successes, finished, s: fledged, q: fledged * 2, fledged });

describe('compareZone', () => {
  const nests = [y(2023, 3, 2, 2, 6), y(2024, 5, 3, 5, 9), y(2025, 10, 6, 9, 20), y(2026, 3, 1, 1, 4)];

  it('compares the season with the mean of the three previous ones', () => {
    const c = compareZone(nests, [], 2026);
    expect(c.nests.value).toBe(3);
    expect(c.nests.baseline).toBe(6);
    expect(c.nests.change).toBe(-0.5);
    expect(c.nests.years).toEqual([2023, 2024, 2025]);
    expect(c.fledged.baseline).toBeCloseTo(35 / 3, 6);
  });

  it('uses only the seasons present', () => {
    const c = compareZone([y(2024, 4, 2, 4, 5), y(2026, 6, 3, 5, 7)], [], 2026);
    expect(c.nests.years).toEqual([2024]);
    expect(c.nests.change).toBe(0.5);
  });

  it('reports rate changes in points and no baseline for the first season', () => {
    const c = compareZone(nests, [], 2023);
    expect(c.nests.baseline).toBeNull();
    const d = compareZone(nests, [], 2026);
    expect(d.rate.points).toBe(true);
    expect(d.rate.value).toBe(1);
  });

  it('computes the effort index against the earlier mean', () => {
    const c = compareZone(nests, [{ year: 2025, k: 20, days: 10 }, { year: 2026, k: 30, days: 10 }], 2026);
    expect(c.effort.value).toBe(300);
    expect(c.effort.baseline).toBe(200);
  });
});

describe('toneOf', () => {
  it('maps changes to the divergent scale', () => {
    expect([-0.5, -0.1, 0, 0.1, 0.5].map(toneOf)).toEqual([0, 1, 2, 3, 4]);
    expect(toneOf(null)).toBe(2);
  });
});
