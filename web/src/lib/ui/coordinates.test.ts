import { describe, expect, it } from 'vitest';
import { formatCoordinates, formatDecimal, isInFrance, parseCoordinates } from './coordinates';

const target = { lat: 48.68, lon: 5.89 };

describe('parseCoordinates', () => {
  it.each([
    '48.68, 5.89',
    '48.68,5.89',
    '48.68 5.89',
    '  48.68   5.89  ',
    '48,68 ; 5,89',
    '48,68; 5,89',
    '48,68, 5,89',
    '48.68N 5.89E',
    '48.68N, 5.89E',
    '48.68° N, 5.89° E',
    'N 48.68 E 5.89',
    '5.89E 48.68N',
    '48°40\'48"N 5°53\'24"E',
    '48°40′48″N 5°53′24″E',
    '48° 40\' 48" N, 5° 53\' 24" E',
    '48°40\'48"N 5°53\'24"e',
  ])('parses %s', (text) => {
    expect(parseCoordinates(text)).toEqual(target);
  });

  it('handles signs and hemispheres', () => {
    expect(parseCoordinates('-33.5 151.2')).toEqual({ lat: -33.5, lon: 151.2 });
    expect(parseCoordinates('48.68S 5.89W')).toEqual({ lat: -48.68, lon: -5.89 });
    expect(parseCoordinates('48.68N 5.89O')).toEqual({ lat: 48.68, lon: -5.89 });
    expect(parseCoordinates('0 0')).toEqual({ lat: 0, lon: 0 });
  });

  it('rounds to five decimals', () => {
    expect(parseCoordinates('48.6800049, 5.8900051')).toEqual({ lat: 48.68, lon: 5.89001 });
  });

  it.each([
    '',
    '   ',
    'abc',
    '48.68',
    '91 5',
    '48 181',
    '-91, 5',
    '48.68N 5.89N',
    '48.68E 5.89W',
    '48°70\'0"N 5°E',
    '48°40\'61"N 5°E',
    '-48.68N 5.89E',
    '48.68 5.89 12',
    '48.68; abc',
  ])('rejects %j', (text) => {
    expect(parseCoordinates(text)).toBeNull();
  });
});

describe('helpers', () => {
  it('formats the parsed result', () => {
    expect(formatCoordinates(target)).toBe('48,68000 N · 5,89000 E');
    expect(formatCoordinates({ lat: -1.5, lon: -2 })).toBe('1,50000 S · 2,00000 O');
    expect(formatDecimal(target)).toBe('48.68000, 5.89000');
  });

  it('detects positions outside France', () => {
    expect(isInFrance(target)).toBe(true);
    expect(isInFrance({ lat: -33.5, lon: 151.2 })).toBe(false);
  });
});
