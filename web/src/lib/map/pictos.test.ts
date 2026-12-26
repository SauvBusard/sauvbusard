import { describe, expect, it } from 'vitest';
import { NEST_STATUSES, SPECIES_CODES } from './palette';
import { NEST_PATHS, marker, markerSvg } from './pictos';

describe('pictograms', () => {
  it('gives every species a distinct silhouette, colour and letter', () => {
    const birds = SPECIES_CODES.map((c) => marker('observation', c, 'light').bird);
    expect(new Set(birds).size).toBe(SPECIES_CODES.length);
    const letters = SPECIES_CODES.map((c) => marker('observation', c, 'light').letter.text);
    expect(new Set(letters).size).toBe(SPECIES_CODES.length);
    const colors = SPECIES_CODES.map((c) => marker('observation', c, 'light').color);
    expect(new Set(colors).size).toBe(SPECIES_CODES.length);
  });

  it('draws observations as a bare silhouette with no badge', () => {
    const svg = markerSvg(marker('observation', 'pygargus', 'light'), 30);
    expect(svg).not.toContain('<rect');
    expect(svg).toContain(marker('observation', 'pygargus', 'light').bird!);
  });

  it('gives every nest status its own egg colour, outline and icon', () => {
    const keys = NEST_STATUSES.map((s) => {
      const e = marker('nest', s, 'light').egg!;
      return [e.fill, e.stroke, e.dash?.join(), e.icon].join('|');
    });
    expect(new Set(keys).size).toBe(NEST_STATUSES.length);
  });

  it('draws nests as a species-coloured cup with the species letter and a status egg', () => {
    const a = marker('nest', 'protected', 'light', 'pygargus');
    const b = marker('nest', 'protected', 'light', 'aeruginosus');
    expect(a.color).not.toBe(b.color);
    expect(a.letter.text).toBe('C');
    expect(b.letter.text).toBe('R');
    expect(a.egg).toEqual(b.egg);
    expect(markerSvg(a, 30)).toContain(NEST_PATHS.cup);
  });

  it('renders every marker in both themes', () => {
    for (const theme of ['light', 'dark'] as const) {
      for (const c of SPECIES_CODES) expect(markerSvg(marker('observation', c, theme), 30)).toContain('<svg');
      for (const s of NEST_STATUSES) expect(markerSvg(marker('nest', s, theme), 30)).toContain('<svg');
    }
  });
});
