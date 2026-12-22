import { describe, expect, it } from 'vitest';
import { brightnessFilter, clampCrop, dragCrop, isIdentity, NO_EDIT, nudgeCrop, outputSize, rotate, rotatedSize } from './imageEdit';
import { isBlurry, laplacianVariance } from './blur';

describe('rotation', () => {
  it('wraps in both directions', () => {
    expect(rotate(270, 90)).toBe(0);
    expect(rotate(0, -90)).toBe(270);
  });
  it('swaps sides on quarter turns', () => {
    expect(rotatedSize(400, 300, 90)).toEqual({ width: 300, height: 400 });
    expect(rotatedSize(400, 300, 180)).toEqual({ width: 400, height: 300 });
  });
});

describe('crop', () => {
  it('keeps the box inside the image and above the minimum size', () => {
    expect(clampCrop({ x: 0.9, y: -1, w: 0.5, h: 0.01 })).toEqual({ x: 0.5, y: 0, w: 0.5, h: 0.05 });
  });
  it('moves without resizing', () => {
    expect(dragCrop({ x: 0.1, y: 0.1, w: 0.5, h: 0.5 }, 'move', 0.2, 0.1)).toEqual({ x: 0.30000000000000004, y: 0.2, w: 0.5, h: 0.5 });
  });
  it('resizes from the south-east handle', () => {
    const next = dragCrop({ x: 0.1, y: 0.1, w: 0.5, h: 0.5 }, 'se', 0.1, -0.2);
    expect(next.w).toBeCloseTo(0.6);
    expect(next.h).toBeCloseTo(0.3);
  });
  it('resizes from the north-west handle keeping the opposite corner', () => {
    const next = dragCrop({ x: 0.2, y: 0.2, w: 0.4, h: 0.4 }, 'nw', 0.1, 0.1);
    expect(next.x + next.w).toBeCloseTo(0.6);
    expect(next.y + next.h).toBeCloseTo(0.6);
  });
  it('nudges with the arrow keys, larger with shift', () => {
    const crop = { x: 0.2, y: 0.2, w: 0.4, h: 0.4 };
    expect(nudgeCrop(crop, 'ArrowRight', false)!.x).toBeCloseTo(0.21);
    expect(nudgeCrop(crop, 'ArrowRight', true)!.x).toBeCloseTo(0.25);
    expect(nudgeCrop(crop, 'a', false)).toBeNull();
  });
});

describe('output size', () => {
  it('applies rotation then crop then the long-side cap', () => {
    const out = outputSize({ width: 4000, height: 3000 }, { rotation: 90, crop: { x: 0, y: 0, w: 1, h: 0.5 }, brightness: 0 }, 2048);
    expect(out.sw).toBe(3000);
    expect(out.sh).toBe(2000);
    expect(out.width).toBe(2048);
    expect(out.height).toBe(Math.round(2000 * (2048 / 3000)));
  });
  it('does not upscale', () => {
    expect(outputSize({ width: 800, height: 600 }, NO_EDIT, 2048)).toMatchObject({ width: 800, height: 600 });
  });
  it('detects identity and builds the brightness filter', () => {
    expect(isIdentity(NO_EDIT)).toBe(true);
    expect(isIdentity({ ...NO_EDIT, brightness: 20 })).toBe(false);
    expect(brightnessFilter(20)).toBe('brightness(1.20)');
    expect(brightnessFilter(-100)).toBe('brightness(0.00)');
  });
});

describe('blur', () => {
  const w = 64;
  const h = 64;
  const sharp = Float32Array.from({ length: w * h }, (_, i) => ((i % w) + Math.floor(i / w)) % 2 === 0 ? 255 : 0);
  const flat = new Float32Array(w * h).fill(120);
  const ramp = Float32Array.from({ length: w * h }, (_, i) => (i % w) * 4);
  it('scores a high-frequency pattern far above a flat or smooth one', () => {
    expect(isBlurry(laplacianVariance(sharp, w, h))).toBe(false);
    expect(isBlurry(laplacianVariance(flat, w, h))).toBe(true);
    expect(isBlurry(laplacianVariance(ramp, w, h))).toBe(true);
  });
});
