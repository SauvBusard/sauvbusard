import { describe, expect, it } from 'vitest';
import { NEST_STATUSES, SPECIES_CODES } from './palette';
import { harrierGlyph, marker, markerSvg } from './pictos';

describe('pictograms', () => {
  it('gives every species a distinct silhouette detail and letter', () => {
    const glyphs = SPECIES_CODES.map((c) => JSON.stringify(harrierGlyph(c)));
    expect(new Set(glyphs).size).toBe(SPECIES_CODES.length);
    const letters = SPECIES_CODES.map((c) => marker('observation', c, 'light').letter?.text);
    expect(new Set(letters).size).toBe(SPECIES_CODES.length);
  });

  it('keeps the nest status encoding on the badge', () => {
    const keys = NEST_STATUSES.map((s) => {
      const m = marker('nest', s, 'light');
      return [m.fill, m.stroke, m.strokeWidth, m.dash?.join(), m.strike, m.dot].join('|');
    });
    expect(new Set(keys).size).toBe(NEST_STATUSES.length);
  });

  it('renders every marker in both themes', () => {
    for (const theme of ['light', 'dark'] as const) {
      for (const c of SPECIES_CODES) expect(markerSvg(marker('observation', c, theme), 30)).toContain('<svg');
      for (const s of NEST_STATUSES) expect(markerSvg(marker('nest', s, theme), 30)).toContain('<svg');
    }
  });
});
