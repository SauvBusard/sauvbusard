import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

const dir = dirname(fileURLToPath(import.meta.url));
const read = (path: string) => JSON.parse(readFileSync(join(dir, path), 'utf8'));
const web = read('brand.json') as {
  species: Record<string, { abbr: string; light: string; dark: string }>;
  nestStatus: Record<string, { fill: string; stroke: string; glyph: string }>;
};
const brand = read('../../../brand/tokens.json') as {
  species: Record<string, { abbr: string; fill: string; fillDark: string }>;
  nestStatus: Record<string, { fill: string; glyph: string; border: string | null }>;
};

describe('web/src/styles/brand.json follows brand/tokens.json', () => {
  it('has the same species with the same abbreviations and colours', () => {
    expect(Object.keys(web.species).sort()).toEqual(Object.keys(brand.species).sort());
    for (const [code, s] of Object.entries(brand.species)) {
      expect(web.species[code]!.abbr, `${code} abbr`).toBe(s.abbr);
      expect(web.species[code]!.light.toLowerCase(), `${code} light`).toBe(s.fill.toLowerCase());
      expect(web.species[code]!.dark.toLowerCase(), `${code} dark`).toBe(s.fillDark.toLowerCase());
    }
  });
  it('has the same nest statuses with the same colours', () => {
    expect(Object.keys(web.nestStatus).sort()).toEqual(Object.keys(brand.nestStatus).sort());
    for (const [code, s] of Object.entries(brand.nestStatus)) {
      const w = web.nestStatus[code]!;
      expect([w.fill, w.stroke, w.glyph].map((c) => c.toLowerCase()), code).toEqual([s.fill, s.border ?? s.fill, s.glyph].map((c) => c.toLowerCase()));
    }
  });
});
