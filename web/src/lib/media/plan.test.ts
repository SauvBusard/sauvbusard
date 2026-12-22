import { describe, expect, it } from 'vitest';
import {
  encodeWithinCap,
  fitLongSide,
  MediaEncodeError,
  PHOTO_DEFAULTS,
  planPhoto,
  qualityLadder,
  ratioMatches,
} from './plan';

describe('fitLongSide', () => {
  it('never upscales', () => {
    expect(fitLongSide({ width: 800, height: 600 }, 2048)).toEqual({ width: 800, height: 600 });
  });

  it('caps the long side of landscape and portrait images', () => {
    expect(fitLongSide({ width: 4000, height: 3000 }, 2048)).toEqual({ width: 2048, height: 1536 });
    expect(fitLongSide({ width: 3000, height: 4000 }, 2048)).toEqual({ width: 1536, height: 2048 });
    expect(fitLongSide({ width: 4032, height: 4032 }, 2048)).toEqual({ width: 2048, height: 2048 });
  });

  it('keeps at least one pixel', () => {
    expect(fitLongSide({ width: 100_000, height: 10 }, 400)).toEqual({ width: 400, height: 1 });
  });
});

describe('ratioMatches (server rule |wt*h - ht*w| <= max(w, h))', () => {
  it('holds for every rounded thumbnail of awkward sizes', () => {
    for (const [w, h] of [
      [2048, 1365],
      [1999, 2048],
      [2048, 67],
      [641, 2048],
      [2048, 2047],
    ] as const) {
      const full = { width: w, height: h };
      expect(ratioMatches(full, fitLongSide(full, 400))).toBe(true);
    }
  });

  it('rejects a distorted thumbnail', () => {
    expect(ratioMatches({ width: 2048, height: 1536 }, { width: 400, height: 400 })).toBe(false);
  });
});

describe('qualityLadder', () => {
  it('steps down to the floor and always includes it', () => {
    expect(qualityLadder(85, 60, 5)).toEqual([85, 80, 75, 70, 65, 60]);
    expect(qualityLadder(82, 60, 5)).toEqual([82, 77, 72, 67, 62, 60]);
  });

  it('clamps out-of-range values', () => {
    expect(qualityLadder(120, 95, 10)).toEqual([100, 95]);
    expect(qualityLadder(50, 70, 5)).toEqual([50]);
  });
});

describe('planPhoto', () => {
  it('plans a 12 MP photo', () => {
    expect(planPhoto({ width: 4000, height: 3000 }, PHOTO_DEFAULTS)).toEqual({
      full: { width: 2048, height: 1536 },
      thumb: { width: 400, height: 300 },
    });
  });

  it('refuses a panorama whose short side falls under 64 px', () => {
    expect(() => planPhoto({ width: 10_000, height: 300 }, PHOTO_DEFAULTS)).toThrow(MediaEncodeError);
  });
});

describe('encodeWithinCap', () => {
  const fakeEncode = (sizes: Record<number, number>) => async (q: number) => new Uint8Array(sizes[q] ?? 0);

  it('keeps the first quality under the cap', async () => {
    const tried: number[] = [];
    const result = await encodeWithinCap(
      async (q) => {
        tried.push(q);
        return fakeEncode({ 85: 2000, 80: 1500, 75: 900 })(q);
      },
      [85, 80, 75, 70],
      1000,
    );
    expect(result.quality).toBe(75);
    expect(tried).toEqual([85, 80, 75]);
  });

  it('accepts a size exactly at the cap', async () => {
    const result = await encodeWithinCap(fakeEncode({ 85: 1000 }), [85], 1000);
    expect(result.bytes.byteLength).toBe(1000);
  });

  it('fails with media_too_large below the floor', async () => {
    await expect(encodeWithinCap(fakeEncode({ 85: 5000, 60: 4000 }), [85, 60], 1000)).rejects.toMatchObject({
      code: 'media_too_large',
    });
  });
});
