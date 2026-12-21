import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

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

function channel(v: number): number {
  const c = v / 255;
  return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
}

function luminance(hex: string): number {
  const n = parseInt(hex.slice(1), 16);
  return 0.2126 * channel((n >> 16) & 255) + 0.7152 * channel((n >> 8) & 255) + 0.0722 * channel(n & 255);
}

function contrast(a: string, b: string): number {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi! + 0.05) / (lo! + 0.05);
}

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
];

const UI: [string, string][] = [
  ['--focus', '--surface'],
  ['--focus', '--canvas'],
  ['--focus', '--surface-selected'],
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

describe('brand species colours', () => {
  const entries = Object.entries(brand.species);
  it.each(entries)('%s light >= 3 on #FFFFFF and dark >= 3 on #16252E', (name, c) => {
    const light = contrast(c.light, '#FFFFFF');
    const dark = contrast(c.dark, '#16252E');
    expect(light, `${name} clair ${c.light} sur blanc : ${light.toFixed(2)}`).toBeGreaterThanOrEqual(3);
    expect(dark, `${name} sombre ${c.dark} sur #16252E : ${dark.toFixed(2)}`).toBeGreaterThanOrEqual(3);
  });
});
