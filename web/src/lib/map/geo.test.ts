import { describe, expect, it } from 'vitest';
import { boundsOfPoints, CLUSTER_MAX_ZOOM, CLUSTER_RADIUS, formatView, parseView } from './geo';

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
  it('clusters overlapping markers up to zoom 16', () => {
    expect(CLUSTER_RADIUS).toBe(36);
    expect(CLUSTER_MAX_ZOOM).toBe(16);
  });
  it('computes bounds', () => {
    expect(boundsOfPoints([])).toBeNull();
    expect(boundsOfPoints([{ lat: 1, lon: 2 }, { lat: 3, lon: -1 }])).toEqual([-1, 1, 2, 3]);
  });
});
