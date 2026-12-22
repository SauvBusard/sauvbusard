import brand from '../../styles/brand.json';
import { prefs, resolvedTheme } from '../../app/prefs.svelte';

export interface Palette {
  dark: boolean;
  text: string;
  muted: string;
  grid: string;
  surface: string;
  primary: string;
  weak: string;
  species: Record<string, string>;
  series: string[];
  seq: string[];
  ramp: string[];
  div: string[];
  font: string;
}

const FONT = "'IBM Plex Sans Variable', system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif";

const species = (key: 'light' | 'dark') => Object.fromEntries(Object.entries(brand.species).map(([code, s]) => [code, s[key]]));

export const LIGHT: Palette = {
  dark: false,
  text: '#0F1A21',
  muted: '#4C6472',
  grid: '#E2D7B3',
  surface: '#FFFFFF',
  primary: '#14503F',
  weak: '#8F8566',
  species: species('light'),
  series: ['#14503F', '#1F4E8C', '#8A5A00', '#7A3B33', '#5E6A72'],
  seq: ['#EAF2E6', '#BFD9C3', '#8CBBA0', '#4F8F74', '#14503F'],
  ramp: ['#5E9A80', '#3F8268', '#25644F', '#0C3D2F'],
  div: ['#B3261E', '#E39A8E', '#F4EEDB', '#8CBBA0', '#14503F'],
  font: FONT,
};

export const DARK: Palette = {
  dark: true,
  text: '#F3EEDC',
  muted: '#A9BAC4',
  grid: '#2B3F4B',
  surface: '#16252E',
  primary: '#6FCFA6',
  weak: '#6F8796',
  species: species('dark'),
  series: ['#6FCFA6', '#9CC3F5', '#E8B04B', '#E39A8E', '#A9B4BB'],
  seq: ['#1D3A33', '#27574A', '#3A7F68', '#5CAF90', '#9BE3C4'],
  ramp: ['#5CAF90', '#7DC9A9', '#A1E0C5', '#D2F5E6'],
  div: ['#F28B82', '#9A5B55', '#2B3F4B', '#3A7F68', '#6FCFA6'],
  font: FONT,
};

export function palette(): Palette {
  void prefs.theme;
  void prefs.systemDark;
  return resolvedTheme() === 'dark' ? DARK : LIGHT;
}

export function speciesFill(p: Palette, code: string): string {
  return p.species[code] ?? p.species.unknown!;
}
