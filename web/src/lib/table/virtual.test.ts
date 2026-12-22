import { describe, expect, it } from 'vitest';
import { OVERSCAN, scrollTopToReveal, windowFor } from './virtual';

describe('windowFor', () => {
  it('renders everything below the threshold', () => {
    expect(windowFor(150, 32, 500, 600)).toEqual({ start: 0, end: 150, offset: 0, total: 4800 });
  });
  it('keeps at most 80 rows in the DOM at 50 000 rows', () => {
    for (const top of [0, 1234, 800_000, 1_599_000]) {
      const w = windowFor(50_000, 32, top, 700);
      expect(w.end - w.start).toBeLessThanOrEqual(80);
      expect(w.end).toBeLessThanOrEqual(50_000);
    }
  });
  it('adds overscan and clamps at the ends', () => {
    const w = windowFor(1000, 32, 3200, 320);
    expect(w.start).toBe(100 - OVERSCAN);
    expect(w.end).toBe(100 + 10 + OVERSCAN);
    expect(w.offset).toBe(w.start * 32);
    expect(windowFor(1000, 32, 0, 320).start).toBe(0);
    expect(windowFor(1000, 32, 999_999, 320).end).toBe(1000);
  });
});

describe('scrollTopToReveal', () => {
  it('scrolls up, down or stays', () => {
    expect(scrollTopToReveal(2, 32, 200, 400, 36)).toBe(64);
    expect(scrollTopToReveal(30, 32, 0, 400, 36)).toBe(30 * 32 + 32 - 400 + 36);
    expect(scrollTopToReveal(5, 32, 100, 400, 36)).toBe(100);
  });
});
