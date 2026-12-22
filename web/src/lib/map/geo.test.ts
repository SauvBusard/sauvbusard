import { describe, expect, it } from 'vitest';
import { boundsOfPoints, cellBounds, cellRing, formatView, groupBlurred, parseView, shouldCluster } from './geo';
import type { MapEntity } from './types';

const e = (key: string, lat: number, lon: number, blurred: boolean, code = 'pygargus', kind: 'observation' | 'nest' = 'observation'): MapEntity => ({
  key,
  id: key,
  kind,
  lat,
  lon,
  blurred,
  code,
});

describe('cells', () => {
  it('builds a square of 5 km around the centre', () => {
    const [w, s, ee, n] = cellBounds(48.68, 5.89);
    expect(((n - s) * 111320).toFixed(0)).toBe('5000');
    expect(((ee - w) * 111320 * Math.cos((48.68 * Math.PI) / 180)).toFixed(0)).toBe('5000');
    expect((w + ee) / 2).toBeCloseTo(5.89, 6);
  });

  it('closes the ring', () => {
    const ring = cellRing(48.68, 5.89);
    expect(ring).toHaveLength(5);
    expect(ring[0]).toEqual(ring[4]);
  });

  it('groups blurred entities by cell and kind, with the dominant code', () => {
    const cells = groupBlurred([
      e('o:1', 48.1, 5.1, true, 'pygargus'),
      e('o:2', 48.1, 5.1, true, 'cyaneus'),
      e('o:3', 48.1, 5.1, true, 'cyaneus'),
      e('o:4', 48.2, 5.1, true),
      e('o:5', 48.3, 5.1, false),
      e('n:1', 48.1, 5.1, true, 'protected', 'nest'),
    ]);
    expect(cells).toHaveLength(3);
    const first = cells.find((c) => c.keys.includes('o:1'))!;
    expect(first.keys).toEqual(['o:1', 'o:2', 'o:3']);
    expect(first.code).toBe('cyaneus');
  });
});

describe('view', () => {
  it('round-trips', () => {
    const text = formatView({ lng: 5.89, lat: 48.68, zoom: 11.54 });
    expect(text).toBe('5.8900,48.6800,11.5');
    expect(parseView(text)).toEqual({ lng: 5.89, lat: 48.68, zoom: 11.5 });
  });

  it('rejects invalid input', () => {
    expect(parseView('a,b,c')).toBeNull();
    expect(parseView('5,200,3')).toBeNull();
    expect(parseView('5,48')).toBeNull();
    expect(parseView(null)).toBeNull();
  });
});

describe('helpers', () => {
  it('clusters beyond 2000 points', () => {
    expect(shouldCluster(2000)).toBe(false);
    expect(shouldCluster(2001)).toBe(true);
  });
  it('computes bounds', () => {
    expect(boundsOfPoints([])).toBeNull();
    expect(boundsOfPoints([{ lat: 1, lon: 2 }, { lat: 3, lon: -1 }])).toEqual([-1, 1, 2, 3]);
  });
});
