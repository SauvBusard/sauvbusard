import { SPECIES_GLYPHS, STATUS_GLYPHS } from './glyphs';
import { nestPaint, speciesPaint, type Theme } from './palette';

export interface Egg {
  fill: string;
  stroke: string;
  dash: number[] | null;
  glyph: string;
  icon: string;
}

export interface Marker {
  kind: 'observation' | 'nest';
  color: string;
  bird: string | null;
  egg: Egg | null;
  letter: { text: string; fill: string };
}

export const MARKER_BOX = 32;

const LETTERS: Record<string, string> = { pygargus: 'C', cyaneus: 'S', aeruginosus: 'R', macrourus: 'P', maillardi: 'M', unknown: '?' };

export const NEST_PATHS = {
  cup: 'M1.5 15.5 L28.5 15.5 C28.5 23 23 27.5 15 27.5 C7 27.5 1.5 23 1.5 15.5 Z',
  egg: 'M15 1.5 C19.6 1.5 22.2 8 22.2 12.5 C22.2 16.6 19 19.5 15 19.5 C11 19.5 7.8 16.6 7.8 12.5 C7.8 8 10.4 1.5 15 1.5 Z',
  twigs: 'M3.4 16.6 L0.6 12.4 M5.6 16.4 L4.6 11.8 M26.6 16.6 L29.4 12.4 M24.4 16.4 L25.4 11.8',
  weave: 'M4.5 19.3 C11 21.6 19 21.6 25.5 19.3 M7.5 23.2 C12 24.8 18 24.8 22.5 23.2',
};
export const CUP_SHADOW = 'rgba(0,0,0,0.4)';
export const CUP_WEAVE = 'rgba(255,255,255,0.7)';
export const CUP_WHITE = '#ffffff';
export const CUP_TRANSFORM = { x: 1, y: 0.5, scale: 0.9 };
export const EGG_ICON = { x: 10, y: 4.2, scale: 10 / 24 };
export const BIRD_TRANSFORM = { x: 1, y: 1, scale: 1.2 };
export const BIRD_OUTLINE = 2.7;
export const BIRD_SHADOW_DY = 1.25;

const surface = (theme: Theme) => (theme === 'light' ? '#ffffff' : '#16252E');

export function observationMarker(code: string, theme: Theme): Marker {
  const color = speciesPaint(code, theme);
  return {
    kind: 'observation',
    color,
    bird: SPECIES_GLYPHS[code] ?? SPECIES_GLYPHS.unknown!,
    egg: null,
    letter: { text: LETTERS[code] ?? '?', fill: color },
  };
}

export function nestMarker(status: string, theme: Theme, species = 'unknown'): Marker {
  const p = nestPaint(status, theme);
  const hollow = p.shape.startsWith('hollow');
  const color = speciesPaint(species, theme);
  return {
    kind: 'nest',
    color,
    bird: null,
    egg: {
      fill: hollow ? (p.shape === 'hollow-dashed' || theme === 'light' ? surface(theme) : '#16252E') : p.fill,
      stroke: p.stroke,
      dash: p.shape === 'hollow-dashed' ? [1.8, 1.4] : null,
      glyph: hollow ? p.stroke : p.glyph,
      icon: STATUS_GLYPHS[status] ?? STATUS_GLYPHS.suspected!,
    },
    letter: { text: LETTERS[species] ?? '?', fill: color },
  };
}

export function marker(kind: 'observation' | 'nest', code: string, theme: Theme, species?: string): Marker {
  return kind === 'observation' ? observationMarker(code, theme) : nestMarker(code, theme, species);
}

export const CHIP = { x: 25.2, y: 25.2, r: 6 };
export const CHIP_TEXT = '#ffffff';

function strokeSvg(d: string, color: string, w: number, extra = ''): string {
  return `<path d="${d}" fill="none" stroke="${color}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"${extra}/>`;
}

function cupSvg(m: Marker): string {
  const t = CUP_TRANSFORM;
  const e = m.egg!;
  const i = EGG_ICON;
  const dash = e.dash ? ` stroke-dasharray="${e.dash.join(' ')}"` : '';
  return (
    `<g transform="translate(${t.x} ${t.y}) scale(${t.scale})">` +
    `<g transform="translate(0 1.5)">${strokeSvg(NEST_PATHS.cup, CUP_SHADOW, 3.2)}</g>` +
    strokeSvg(NEST_PATHS.egg, CUP_WHITE, 3.2) +
    strokeSvg(NEST_PATHS.cup, CUP_WHITE, 3.2) +
    strokeSvg(NEST_PATHS.twigs, CUP_WHITE, 4.6) +
    `<path d="${NEST_PATHS.egg}" fill="${e.fill}" stroke="${e.stroke}" stroke-width="1.2"${dash}/>` +
    `<path d="${e.icon}" fill="${e.glyph}" transform="translate(${i.x} ${i.y}) scale(${i.scale})"/>` +
    strokeSvg(NEST_PATHS.twigs, m.color, 1.8) +
    `<path d="${NEST_PATHS.cup}" fill="${m.color}"/>` +
    strokeSvg(NEST_PATHS.weave, CUP_WEAVE, 1.1) +
    '</g>'
  );
}

function birdSvg(m: Marker): string {
  const t = BIRD_TRANSFORM;
  const d = m.bird!;
  return (
    `<g transform="translate(${t.x} ${t.y}) scale(${t.scale})">` +
    `<g transform="translate(0 ${BIRD_SHADOW_DY})"><path d="${d}" fill="${CUP_SHADOW}" stroke="${CUP_SHADOW}" stroke-width="${BIRD_OUTLINE}" stroke-linejoin="round"/></g>` +
    `<path d="${d}" fill="${CUP_WHITE}" stroke="${CUP_WHITE}" stroke-width="${BIRD_OUTLINE}" stroke-linejoin="round"/>` +
    `<path d="${d}" fill="${m.color}"/>` +
    '</g>'
  );
}

export function chipSvg(m: Marker): string {
  return `<circle cx="${CHIP.x}" cy="${CHIP.y}" r="${CHIP.r}" fill="${m.letter.fill}" stroke="${CUP_WHITE}" stroke-width="1.2"/><text x="${CHIP.x}" y="${CHIP.y + 0.4}" text-anchor="middle" dominant-baseline="central" font-family="IBM Plex Sans Variable, system-ui, sans-serif" font-size="9" font-weight="800" fill="${CHIP_TEXT}">${m.letter.text}</text>`;
}

export function markerSvg(m: Marker, size: number): string {
  return `<svg class="mark" style="flex:none" width="${size}" height="${size}" viewBox="0 0 ${MARKER_BOX} ${MARKER_BOX}" aria-hidden="true">${m.egg ? cupSvg(m) : birdSvg(m)}${chipSvg(m)}</svg>`;
}
