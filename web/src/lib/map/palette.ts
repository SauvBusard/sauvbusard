import brand from '../../styles/brand.json';

export type Theme = 'light' | 'dark';

export interface NestPaint {
  fill: string;
  stroke: string;
  glyph: string;
  shape: string;
}

const NEST_DARK: Record<string, { fill: string; stroke: string; glyph: string }> = {
  suspected: { fill: '#16252E', stroke: '#A9BAC4', glyph: '#A9BAC4' },
  located: { fill: '#F2B632', stroke: '#F3EEDC', glyph: '#0F1A21' },
  marked: { fill: '#E8B04B', stroke: '#E8B04B', glyph: '#0F1A21' },
  protected: { fill: '#6FCFA6', stroke: '#6FCFA6', glyph: '#0F1A21' },
  fledged: { fill: '#5FB3CE', stroke: '#5FB3CE', glyph: '#0F1A21' },
  fledged_cleared: { fill: '#5FB3CE', stroke: '#5FB3CE', glyph: '#0F1A21' },
  failed_protected: { fill: '#E39A8E', stroke: '#E39A8E', glyph: '#0F1A21' },
  failed: { fill: '#E39A8E', stroke: '#E39A8E', glyph: '#0F1A21' },
};

export const NEST_STATUSES = Object.keys(brand.nestStatus);
export const SPECIES_CODES = Object.keys(brand.species);

export function speciesPaint(code: string, theme: Theme): string {
  const s = (brand.species as Record<string, { light: string; dark: string }>)[code] ?? brand.species.unknown;
  return s[theme];
}

export function nestPaint(status: string, theme: Theme): NestPaint {
  const light = (brand.nestStatus as Record<string, NestPaint>)[status] ?? brand.nestStatus.suspected;
  if (theme === 'light') return light;
  const dark = NEST_DARK[status] ?? NEST_DARK.suspected!;
  return { ...dark, shape: light.shape };
}

export function speciesMatch(theme: Theme): unknown[] {
  const expr: unknown[] = ['match', ['get', 'code']];
  for (const code of SPECIES_CODES) {
    if (code !== 'unknown') expr.push(code, speciesPaint(code, theme));
  }
  expr.push(speciesPaint('unknown', theme));
  return expr;
}

export function colorFor(kind: 'observation' | 'nest', code: string, theme: Theme): string {
  return kind === 'observation' ? speciesPaint(code, theme) : nestPaint(code, theme).stroke;
}

export const DENSITY_RAMP = ['rgba(242,210,122,0)', '#F2D27A', '#F2B632', '#4F8F74', '#14503F'];

export const INK = '#0F1A21';
export const GOLD = '#F2B632';
