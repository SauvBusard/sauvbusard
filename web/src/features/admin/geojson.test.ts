import { describe, expect, it } from 'vitest';
import { GeoJsonError, MAX_BYTES, nameFor, parseGeoJson } from './geojson';

const ring = [[5, 48], [6, 48], [6, 49], [5, 48]];
const fc = (geometry: unknown, properties: unknown = { nom: 'Sud' }) => JSON.stringify({ type: 'FeatureCollection', features: [{ type: 'Feature', properties, geometry }] });

describe('parseGeoJson', () => {
  it('reads a polygon and lists property keys', () => {
    const r = parseGeoJson(fc({ type: 'Polygon', coordinates: [ring] }));
    expect(r.candidates).toHaveLength(1);
    expect(r.keys).toEqual(['nom']);
    expect(nameFor(r.candidates[0]!, 'nom', 0)).toBe('Sud');
  });
  it('splits a multipolygon with suffixes', () => {
    const r = parseGeoJson(fc({ type: 'MultiPolygon', coordinates: [[ring], [ring]] }));
    expect(r.candidates.map((c, i) => nameFor(c, 'nom', i))).toEqual(['Sud (1)', 'Sud (2)']);
  });
  it('falls back to a numbered name and truncates', () => {
    const r = parseGeoJson(fc({ type: 'Polygon', coordinates: [ring] }, { nom: 'x'.repeat(200) }));
    expect(nameFor(r.candidates[0]!, 'nom', 0)).toHaveLength(128);
    expect(nameFor(r.candidates[0]!, null, 2)).toBe('Secteur 3');
  });
  it('rejects points, bad rings, out of range and oversize', () => {
    expect(() => parseGeoJson(fc({ type: 'Point', coordinates: [1, 2] }))).toThrow(GeoJsonError);
    expect(() => parseGeoJson(fc({ type: 'Polygon', coordinates: [[[5, 48], [6, 48], [5, 48]]] }))).toThrow(/anneau/);
    expect(() => parseGeoJson(fc({ type: 'Polygon', coordinates: [[[500, 48], [6, 48], [6, 49], [500, 48]]] }))).toThrow(/anneau/);
    expect(() => parseGeoJson(fc({ type: 'Polygon', coordinates: [[[5, 48], [6, 48], [6, 49], [5, 49]]] }))).toThrow(/anneau/);
    expect(() => parseGeoJson('{', 1)).toThrow(/JSON/);
    expect(() => parseGeoJson('{}', MAX_BYTES + 1)).toThrow(/volumineux/);
  });
});
