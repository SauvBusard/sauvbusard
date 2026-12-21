import { describe, expect, it } from 'vitest';
import { coordinatesText, directionsUrl, geoUri } from './geo';

const exact = { lat: 48.68, lon: 5.89, location_precision: 'exact' as const, sensitive: true };

describe('geo', () => {
  it('builds geo and directions links with the exact coordinates', () => {
    expect(geoUri(exact)).toBe('geo:48.68000,5.89000');
    expect(directionsUrl(exact)).toBe('https://www.openstreetmap.org/directions?route=;48.68000,5.89000');
    expect(coordinatesText(exact)).toBe('48.68000, 5.89000');
  });
  it('builds nothing for a blurred sensitive observation', () => {
    const blurred = { ...exact, location_precision: 'blurred' as const };
    expect(geoUri(blurred)).toBeNull();
    expect(directionsUrl(blurred)).toBeNull();
    expect(coordinatesText(blurred)).toBeNull();
  });
});
