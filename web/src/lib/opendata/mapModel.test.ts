import { describe, expect, it } from 'vitest';
import { classOf, countThresholds, emptyBounds, extend, fit, pathOf } from './mapModel';

describe('map model', () => {
  it('fits bounds inside the view', () => {
    const b = emptyBounds();
    extend(b, 5, 48);
    extend(b, 7, 49);
    const proj = fit(b, 640, 420, 16)!;
    const [x0, y0] = proj.project(5, 49);
    const [x1, y1] = proj.project(7, 48);
    for (const v of [x0, x1]) expect(v).toBeGreaterThanOrEqual(15);
    for (const v of [y0, y1]) expect(v).toBeGreaterThanOrEqual(15);
    expect(Math.max(x0, x1)).toBeLessThanOrEqual(625);
    expect(Math.max(y0, y1)).toBeLessThanOrEqual(405);
  });

  it('returns null without data', () => {
    expect(fit(emptyBounds())).toBeNull();
  });

  it('classifies rates against thresholds', () => {
    expect(classOf(0.1, [0.2, 0.4, 0.6, 0.8])).toBe(0);
    expect(classOf(0.5, [0.2, 0.4, 0.6, 0.8])).toBe(2);
    expect(classOf(1, [0.2, 0.4, 0.6, 0.8])).toBe(4);
  });

  it('builds strictly increasing count thresholds', () => {
    const t = countThresholds([1, 1, 1, 2, 3, 9, 20]);
    for (let i = 1; i < t.length; i++) expect(t[i]!).toBeGreaterThan(t[i - 1]!);
  });

  it('writes closed SVG paths', () => {
    const { d } = pathOf({ type: 'Polygon', coordinates: [[[0, 0], [1, 0], [1, 1], [0, 0]]] }, (x, y) => [x, y]);
    expect(d.startsWith('M0.0 0.0')).toBe(true);
    expect(d.endsWith('Z')).toBe(true);
  });
});
