import { describe, expect, it } from 'vitest';
import { coordinatesText, directionsUrl, geoUri } from './geo';

const exact = { lat: 48.68, lon: 5.89 };

describe('geo', () => {
  it('builds geo and directions links with the exact coordinates', () => {
    expect(geoUri(exact)).toBe('geo:48.68000,5.89000');
    expect(directionsUrl(exact)).toBe('https://www.openstreetmap.org/directions?route=;48.68000,5.89000');
    expect(coordinatesText(exact)).toBe('48.68000, 5.89000');
  });
  it('keeps five decimals so the point stays exact', () => {
    const near = { lat: 48.683214, lon: 5.894567 };
    expect(coordinatesText(near)).toBe('48.68321, 5.89457');
  });
});
