export type Coordinates = { lat: number; lon: number };

const NUM = String.raw`\d+(?:[.,]\d+)?`;
const COMPONENT = new RegExp(
  String.raw`^(?:([NSEWO])\s*)?(-?${NUM})(?:\s*°\s*(?:(${NUM})\s*['′’]\s*)?(?:(${NUM})\s*(?:"|″|”|'')\s*)?)?(?:\s*([NSEWO]))?$`,
  'i',
);
const SEPARATOR = /\s*[;,]\s*|\s+/g;

type Part = { value: number; axis: 'lat' | 'lon' | null };

function num(text: string): number {
  return Number(text.replace(',', '.'));
}

function parsePart(text: string): Part | null {
  const m = COMPONENT.exec(text.trim());
  if (!m) return null;
  const [, prefix, deg, min, sec, suffix] = m;
  const letters = [prefix, suffix].filter((l): l is string => !!l).map((l) => l.toUpperCase());
  if (letters.length > 1) return null;
  const letter = letters[0];
  let value = num(deg!);
  const minutes = min === undefined ? 0 : num(min);
  const seconds = sec === undefined ? 0 : num(sec);
  if (minutes >= 60 || seconds >= 60) return null;
  if (letter && deg!.startsWith('-')) return null;
  const negative = deg!.startsWith('-');
  value = Math.abs(value) + minutes / 60 + seconds / 3600;
  if (negative) value = -value;
  if (!letter) return { value, axis: null };
  if (letter === 'N' || letter === 'S') return { value: letter === 'S' ? -value : value, axis: 'lat' };
  return { value: letter === 'W' || letter === 'O' ? -value : value, axis: 'lon' };
}

function round5(value: number): number {
  return Math.round(value * 1e5) / 1e5 + 0;
}

export function parseCoordinates(input: string): Coordinates | null {
  const text = input.trim();
  if (!text) return null;
  const candidates: [string, string][] = [];
  const re = new RegExp(SEPARATOR.source, 'g');
  for (const sep of text.matchAll(re)) {
    const index = sep.index!;
    const left = text.slice(0, index);
    const right = text.slice(index + sep[0].length);
    if (left && right) candidates.push([left, right]);
  }
  for (const [a, b] of candidates) {
    const first = parsePart(a);
    const second = parsePart(b);
    if (!first || !second) continue;
    const swapped = first.axis === 'lon' || second.axis === 'lat';
    const lat = swapped ? second : first;
    const lon = swapped ? first : second;
    if (lat.axis === 'lon' || lon.axis === 'lat') continue;
    if (Math.abs(lat.value) > 90 || Math.abs(lon.value) > 180) continue;
    return { lat: round5(lat.value), lon: round5(lon.value) };
  }
  return null;
}

export function isInFrance({ lat, lon }: Coordinates): boolean {
  return lat >= 41 && lat <= 51.5 && lon >= -5.5 && lon <= 9.9;
}

const fixed = new Intl.NumberFormat('fr-FR', { minimumFractionDigits: 5, maximumFractionDigits: 5 });

export function formatCoordinates({ lat, lon }: Coordinates): string {
  return `${fixed.format(Math.abs(lat))} ${lat < 0 ? 'S' : 'N'} · ${fixed.format(Math.abs(lon))} ${lon < 0 ? 'O' : 'E'}`;
}

export function formatDecimal({ lat, lon }: Coordinates): string {
  return `${lat.toFixed(5)}, ${lon.toFixed(5)}`;
}
