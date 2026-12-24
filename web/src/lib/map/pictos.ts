import { nestPaint, speciesPaint, type Theme } from './palette';

export interface Cut {
  d: string;
  w?: number;
}

export interface Glyph {
  solid: string[];
  cuts: Cut[];
}

export interface Marker {
  kind: 'observation' | 'nest';
  badge: 'circle' | 'square';
  fill: string;
  stroke: string;
  strokeWidth: number;
  dash: number[] | null;
  glyph: string;
  cut: string;
  halo: string;
  shapes: Glyph;
  strike: string | null;
  dot: string | null;
  letter: { text: string; color: string } | null;
}

export const MARKER_BOX = 32;
export const GLYPH_BOX = 24;
export const GLYPH_OFFSET = 4;

const LETTERS: Record<string, string> = { pygargus: 'C', cyaneus: 'S', aeruginosus: 'R', macrourus: 'P', maillardi: 'M', unknown: '?' };

function mirror(d: string): string {
  let i = 0;
  return d.replace(/-?\d*\.?\d+/g, (n) => {
    const v = Number(n);
    return String(i++ % 2 === 0 ? Math.round((24 - v) * 100) / 100 : v);
  });
}

const both = (d: string): string[] => [d, mirror(d)];

interface Wing {
  tx: number;
  ty: number;
  by: number;
  tw: number;
  te: number;
}

const WINGS: Record<string, Wing> = {
  pygargus: { tx: 22.8, ty: 8.6, by: 12.4, tw: 1.9, te: 21.6 },
  cyaneus: { tx: 22.6, ty: 8.2, by: 13.2, tw: 2.4, te: 21.2 },
  aeruginosus: { tx: 22.4, ty: 7, by: 13.8, tw: 2.8, te: 20.4 },
  macrourus: { tx: 22.8, ty: 8.8, by: 12.2, tw: 1.8, te: 21.8 },
  maillardi: { tx: 21.8, ty: 8, by: 14, tw: 3, te: 19.8 },
  unknown: { tx: 22.6, ty: 8.2, by: 13.2, tw: 2.4, te: 21.2 },
};

function halfHarrier(w: Wing): string {
  const { tx, ty, by, tw, te } = w;
  return [
    'M12 3 C13.3 3 14.1 3.9 14.1 5.2 L13.4 7',
    `C16.4 6.7 ${tx - 4.5} ${ty - 1.3} ${tx} ${ty}`,
    `C${tx - 2.6} ${ty + 1.2} ${tx - 6} ${by - 1.8} 14.3 ${by}`,
    `L14.5 ${by + 1.2}`,
    `L${12 + tw} ${te} L12 ${te - 1.2} Z`,
  ].join(' ');
}

function harrierCuts(code: string, w: Wing): Cut[] {
  const bar = (d: string): Cut[] => both(d).map((x) => ({ d: x, w: 1 }));
  switch (code) {
    case 'pygargus':
      return bar(`M17.4 7.6 L18.4 ${w.by - 2.2}`);
    case 'cyaneus':
      return [{ d: 'M10.3 15.6 C10.3 14.2 13.7 14.2 13.7 15.6 C13.7 17.2 10.3 17.2 10.3 15.6 Z' }];
    case 'aeruginosus':
      return bar(`M15 ${w.by - 1.6} L${w.tx - 3.4} ${w.ty + 1.4}`);
    case 'macrourus':
      return [{ d: 'M10.3 7.4 Q12 8.8 13.7 7.4', w: 1 }, ...bar(`M${w.tx - 3} ${w.ty - 0.2} L${w.tx - 2.7} ${w.ty + 1.2}`)];
    case 'maillardi':
      return [{ d: 'M12 15.6 L12 19', w: 1 }];
    default:
      return [];
  }
}

export function harrierGlyph(code: string): Glyph {
  const w = WINGS[code] ?? WINGS.unknown!;
  const half = halfHarrier(w);
  return { solid: both(half), cuts: harrierCuts(code, w) };
}

export const CHICK_GLYPH: Glyph = {
  solid: [
    'M4.2 15.4 H19.8 C19.8 19.7 16.4 21.9 12 21.9 C7.6 21.9 4.2 19.7 4.2 15.4 Z',
    'M12 4.6 a5.3 5.3 0 1 1 0 10.6 a5.3 5.3 0 1 1 0 -10.6 Z',
    'M11 4.9 C10.6 3 11.8 2.5 12.3 4.4 C12.8 2.8 14 3.2 13.1 5.1 Z',
  ],
  cuts: [
    { d: 'M3.4 15.4 H20.6', w: 1.3 },
    { d: 'M9.5 9.2 a1 1 0 1 0 2 0 a1 1 0 1 0 -2 0 Z' },
    { d: 'M12.5 9.2 a1 1 0 1 0 2 0 a1 1 0 1 0 -2 0 Z' },
    { d: 'M10.7 11.3 L13.3 11.3 L12 13.1 Z' },
    { d: 'M7.2 17.6 L11 18.5', w: 0.8 },
    { d: 'M13.2 18.9 L16.9 17.6', w: 0.8 },
  ],
};

const surface = (theme: Theme) => (theme === 'light' ? '#ffffff' : '#16252E');
const halo = (theme: Theme) => (theme === 'light' ? 'rgba(255,255,255,0.96)' : 'rgba(15,26,33,0.96)');

export function observationMarker(code: string, theme: Theme): Marker {
  const color = speciesPaint(code, theme);
  const glyph = theme === 'light' ? '#ffffff' : '#0F1A21';
  return {
    kind: 'observation',
    badge: 'circle',
    fill: color,
    stroke: color,
    strokeWidth: 0,
    dash: null,
    glyph,
    cut: color,
    halo: halo(theme),
    shapes: harrierGlyph(code),
    strike: null,
    dot: null,
    letter: { text: LETTERS[code] ?? '?', color },
  };
}

export function nestMarker(status: string, theme: Theme): Marker {
  const p = nestPaint(status, theme);
  const hollow = p.shape.startsWith('hollow');
  const struck = p.shape === 'struck' || p.shape === 'hollow-struck';
  const fill = hollow ? (p.shape === 'hollow-dashed' || theme === 'light' ? surface(theme) : '#16252E') : p.fill;
  const glyph = hollow ? p.stroke : p.glyph;
  return {
    kind: 'nest',
    badge: 'square',
    fill,
    stroke: p.stroke,
    strokeWidth: p.shape === 'hollow' || p.shape === 'hollow-struck' ? 2.6 : p.shape === 'hollow-dashed' ? 1.8 : 1.4,
    dash: p.shape === 'hollow-dashed' ? [3.2, 2.4] : null,
    glyph,
    cut: fill,
    halo: halo(theme),
    shapes: CHICK_GLYPH,
    strike: struck ? (hollow ? p.stroke : p.glyph) : null,
    dot: p.shape === 'filled-dot' ? p.glyph : null,
    letter: null,
  };
}

export function marker(kind: 'observation' | 'nest', code: string, theme: Theme): Marker {
  return kind === 'observation' ? observationMarker(code, theme) : nestMarker(code, theme);
}

export const BADGE = { c: 14.5, r: 12.2, side: 24.4, radius: 7 };
export const CHIP = { x: 25.2, y: 25.2, r: 6 };
export const GLYPH_SCALE = 0.9;
export const GLYPH_ORIGIN = 14.5 - 12 * GLYPH_SCALE;
export const STRIKE = 'M7.2 21.8 L21.8 7.2';
export const DOT = { x: 21.4, y: 7.6, r: 2 };

export function markerSvg(m: Marker, size: number): string {
  const c = BADGE.c;
  const s = BADGE.side;
  const o = c - s / 2;
  const shape = (extra: string) =>
    m.badge === 'circle'
      ? `<circle cx="${c}" cy="${c}" r="${BADGE.r}" ${extra}/>`
      : `<rect x="${o}" y="${o}" width="${s}" height="${s}" rx="${BADGE.radius}" ${extra}/>`;
  const haloShape =
    m.badge === 'circle'
      ? `<circle cx="${c}" cy="${c}" r="${BADGE.r + 1.6}" fill="${m.halo}"/>`
      : `<rect x="${o - 1.6}" y="${o - 1.6}" width="${s + 3.2}" height="${s + 3.2}" rx="${BADGE.radius + 1.6}" fill="${m.halo}"/>`;
  const dash = m.dash ? ` stroke-dasharray="${m.dash.join(' ')}"` : '';
  const stroke = m.strokeWidth ? ` stroke="${m.stroke}" stroke-width="${m.strokeWidth}"${dash}` : '';
  const g = m.shapes;
  const solids = g.solid.map((d) => `<path d="${d}" fill="${m.glyph}"/>`).join('');
  const cuts = g.cuts
    .map((x) => (x.w ? `<path d="${x.d}" fill="none" stroke="${m.cut}" stroke-width="${x.w}" stroke-linecap="round"/>` : `<path d="${x.d}" fill="${m.cut}"/>`))
    .join('');
  const strike = m.strike ? `<path d="${STRIKE}" stroke="${m.strike}" stroke-width="2.4" stroke-linecap="round" fill="none"/>` : '';
  const dot = m.dot ? `<circle cx="${DOT.x}" cy="${DOT.y}" r="${DOT.r}" fill="${m.dot}"/>` : '';
  const letter = m.letter
    ? `<circle cx="${CHIP.x}" cy="${CHIP.y}" r="${CHIP.r}" fill="${m.halo}" stroke="${m.letter.color}" stroke-width="1.2"/><text x="${CHIP.x}" y="${CHIP.y + 0.4}" text-anchor="middle" dominant-baseline="central" font-family="IBM Plex Sans Variable, system-ui, sans-serif" font-size="9" font-weight="700" fill="${m.letter.color}">${m.letter.text}</text>`
    : '';
  return `<svg width="${size}" height="${size}" viewBox="0 0 ${MARKER_BOX} ${MARKER_BOX}" aria-hidden="true">${haloShape}${shape(`fill="${m.fill}"${stroke}`)}<g transform="translate(${GLYPH_ORIGIN} ${GLYPH_ORIGIN}) scale(${GLYPH_SCALE})">${solids}${cuts}</g>${strike}${dot}${letter}</svg>`;
}
