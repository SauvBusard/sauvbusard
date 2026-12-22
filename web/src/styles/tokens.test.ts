import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { contrast, mix } from './contrast';

const dir = dirname(fileURLToPath(import.meta.url));
const css = readFileSync(join(dir, 'tokens.css'), 'utf8');
const brand = JSON.parse(readFileSync(join(dir, 'brand.json'), 'utf8')) as {
  species: Record<string, { light: string; dark: string }>;
};

function block(selector: string): Record<string, string> {
  const start = css.indexOf(`${selector} {`);
  if (start < 0) throw new Error(`bloc introuvable : ${selector}`);
  const end = css.indexOf('}', start);
  const tokens: Record<string, string> = {};
  for (const m of css.slice(start, end).matchAll(/(--[\w-]+):\s*(#[0-9a-fA-F]{6})\s*;/g)) tokens[m[1]!] = m[2]!;
  return tokens;
}

const themes: Record<string, Record<string, string>> = {
  light: block(':root'),
  dark: { ...block(':root'), ...block(":root[data-theme='dark']") },
};

const TEXT: [string, string][] = [
  ['--text', '--surface'],
  ['--text', '--surface-muted'],
  ['--text', '--surface-selected'],
  ['--text', '--canvas'],
  ['--text-muted', '--surface'],
  ['--text-muted', '--surface-muted'],
  ['--text-muted', '--surface-selected'],
  ['--text-muted', '--canvas'],
  ['--primary', '--surface'],
  ['--primary', '--canvas'],
  ['--on-primary', '--primary-fill'],
  ['--on-primary', '--primary-fill-hover'],
  ['--on-accent', '--accent'],
  ['--danger', '--surface'],
  ['--danger', '--danger-surface'],
  ['--warning', '--surface'],
  ['--warning-text', '--warning-surface'],
  ['--info', '--surface'],
  ['--info', '--info-surface'],
  ['--primary', '--surface-muted'],
  ['--primary', '--surface-selected'],
  ['--danger', '--canvas'],
  ['--danger', '--surface-muted'],
  ['--warning-text', '--surface'],
  ['--warning-text', '--canvas'],
  ['--info', '--canvas'],
  ['--info', '--surface-muted'],
  ['--on-danger', '--danger'],
];

const UI: [string, string][] = [
  ['--focus', '--surface'],
  ['--focus', '--canvas'],
  ['--focus', '--surface-selected'],
  ['--focus', '--surface-muted'],
  ['--control-border', '--surface'],
];

const UI_BY_THEME: Record<string, [string, string][]> = {
  light: [['--control-border', '--surface-muted']],
  dark: [['--control-border', '--canvas'], ['--control-border', '--surface-muted']],
};

function check(theme: string, fg: string, bg: string, min: number): void {
  const colors = themes[theme]!;
  expect(colors[fg], `${fg} manquant (${theme})`).toBeDefined();
  expect(colors[bg], `${bg} manquant (${theme})`).toBeDefined();
  const ratio = contrast(colors[fg]!, colors[bg]!);
  expect(ratio, `${fg} sur ${bg} (${theme}) : ${ratio.toFixed(2)} < ${min}`).toBeGreaterThanOrEqual(min);
}

describe.each(['light', 'dark'])('tokens %s', (theme) => {
  it.each(TEXT)('text %s on %s >= 4.5', (fg, bg) => check(theme, fg, bg, 4.5));
  it.each([...UI, ...UI_BY_THEME[theme]!])('ui %s on %s >= 3', (fg, bg) => check(theme, fg, bg, 3));
});

describe.each(['light', 'dark'])('status pills %s', (theme) => {
  it('success pill text stays readable on its tinted background', () => {
    const c = themes[theme]!;
    const bg = mix(c['--primary']!, c['--surface']!, 0.14);
    expect(contrast(c['--primary']!, bg)).toBeGreaterThanOrEqual(4.5);
  });
  it('accent pill and neutral pill stay readable', () => {
    const c = themes[theme]!;
    expect(contrast(c['--on-accent']!, c['--accent']!)).toBeGreaterThanOrEqual(4.5);
    expect(contrast(c['--text-muted']!, c['--surface-muted']!)).toBeGreaterThanOrEqual(4.5);
  });
});

describe('brand species colours', () => {
  const entries = Object.entries(brand.species);
  const SURFACES = ['--surface', '--surface-muted', '--canvas', '--surface-selected'];
  it.each(entries)('%s stays >= 3 on every surface of both themes', (name, c) => {
    for (const [theme, hex] of [['light', c.light], ['dark', c.dark]] as const) {
      for (const surface of SURFACES) {
        const ratio = contrast(hex, themes[theme]![surface]!);
        expect(ratio, `${name} ${theme} ${hex} sur ${surface} : ${ratio.toFixed(2)}`).toBeGreaterThanOrEqual(3);
      }
    }
  });
  it.each(entries)('%s light >= 3 on #FFFFFF and dark >= 3 on #16252E', (name, c) => {
    const light = contrast(c.light, '#FFFFFF');
    const dark = contrast(c.dark, '#16252E');
    expect(light, `${name} clair ${c.light} sur blanc : ${light.toFixed(2)}`).toBeGreaterThanOrEqual(3);
    expect(dark, `${name} sombre ${c.dark} sur #16252E : ${dark.toFixed(2)}`).toBeGreaterThanOrEqual(3);
  });
});
