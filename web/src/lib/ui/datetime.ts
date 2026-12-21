export const MONTHS_FR = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
export const DAYS_FR = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
export const DAYS_FR_SHORT = ['lu', 'ma', 'me', 'je', 've', 'sa', 'di'];

export interface YMD {
  y: number;
  m: number;
  d: number;
}

function pad(n: number, width = 2): string {
  return String(n).padStart(width, '0');
}

export function daysInMonth(y: number, m: number): number {
  return new Date(Date.UTC(y, m, 0)).getUTCDate();
}

export function isRealDate(y: number, m: number, d: number): boolean {
  return y >= 1 && y <= 9999 && m >= 1 && m <= 12 && d >= 1 && d <= daysInMonth(y, m);
}

export function toIso({ y, m, d }: YMD): string {
  return `${pad(y, 4)}-${pad(m)}-${pad(d)}`;
}

export function fromIso(iso: string): YMD | null {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso);
  if (!match) return null;
  const [y, m, d] = [Number(match[1]), Number(match[2]), Number(match[3])];
  return isRealDate(y, m, d) ? { y, m, d } : null;
}

export function formatDate(iso: string): string {
  const parts = fromIso(iso);
  return parts ? `${pad(parts.d)}/${pad(parts.m)}/${pad(parts.y, 4)}` : '';
}

export function parseDate(text: string): string | null {
  const value = text.trim();
  const iso = fromIso(value);
  if (iso) return toIso(iso);
  const match = /^(\d{1,2})[/.\-\s]?(\d{1,2})[/.\-\s]?(\d{4})$/.exec(value);
  if (!match) return null;
  const [d, m, y] = [Number(match[1]), Number(match[2]), Number(match[3])];
  return isRealDate(y, m, d) ? toIso({ y, m, d }) : null;
}

export function maskDate(text: string): string {
  const trimmed = text.trim();
  if (/^\d{4}-/.test(trimmed)) {
    const iso = fromIso(trimmed);
    return iso ? formatDate(toIso(iso)) : trimmed.slice(0, 10);
  }
  const tokens = text.split(/\D+/).filter(Boolean);
  if (!tokens.length) return '';
  const lens = [2, 2, 4];
  const parts = [''];
  let index = 0;
  let done = false;
  tokens.forEach((token, t) => {
    for (const ch of token) {
      if (done) return;
      if (parts[index]!.length >= lens[index]!) {
        if (index === 2) {
          done = true;
          return;
        }
        index++;
        parts[index] = '';
      }
      parts[index] += ch;
    }
    if (t < tokens.length - 1 && index < 2) {
      index++;
      parts[index] = '';
    }
  });
  if (/\D$/.test(text) && index < 2 && parts[index]) parts.push('');
  return parts.join('/');
}

export function addDays(iso: string, delta: number): string {
  const parts = fromIso(iso);
  if (!parts) return iso;
  const date = new Date(Date.UTC(parts.y, parts.m - 1, parts.d + delta));
  return toIso({ y: date.getUTCFullYear(), m: date.getUTCMonth() + 1, d: date.getUTCDate() });
}

export function addMonths(iso: string, delta: number): string {
  const parts = fromIso(iso);
  if (!parts) return iso;
  const index = parts.y * 12 + (parts.m - 1) + delta;
  const y = Math.floor(index / 12);
  const m = (index % 12) + 1;
  return toIso({ y, m, d: Math.min(parts.d, daysInMonth(y, m)) });
}

export function weekdayIndex(iso: string): number {
  const parts = fromIso(iso);
  if (!parts) return 0;
  return (new Date(Date.UTC(parts.y, parts.m - 1, parts.d)).getUTCDay() + 6) % 7;
}

export function startOfWeek(iso: string): string {
  return addDays(iso, -weekdayIndex(iso));
}

export function endOfWeek(iso: string): string {
  return addDays(iso, 6 - weekdayIndex(iso));
}

export interface DayCell {
  iso: string;
  day: number;
  inMonth: boolean;
}

export function monthGrid(y: number, m: number): DayCell[][] {
  const first = toIso({ y, m, d: 1 });
  let cursor = startOfWeek(first);
  const weeks: DayCell[][] = [];
  for (let w = 0; w < 6; w++) {
    const row: DayCell[] = [];
    for (let i = 0; i < 7; i++) {
      const parts = fromIso(cursor) as YMD;
      row.push({ iso: cursor, day: parts.d, inMonth: parts.m === m && parts.y === y });
      cursor = addDays(cursor, 1);
    }
    weeks.push(row);
  }
  return weeks;
}

export function monthTitle(iso: string): string {
  const parts = fromIso(iso);
  return parts ? `${MONTHS_FR[parts.m - 1]} ${parts.y}` : '';
}

export function longDate(iso: string): string {
  const parts = fromIso(iso);
  if (!parts) return '';
  return `${DAYS_FR[weekdayIndex(iso)]} ${parts.d === 1 ? '1er' : parts.d} ${MONTHS_FR[parts.m - 1]} ${parts.y}`;
}

export function clampDate(iso: string, min?: string, max?: string): string {
  if (min && iso < min) return min;
  if (max && iso > max) return max;
  return iso;
}

export function isValidTime(value: string): boolean {
  return /^([01]\d|2[0-3]):[0-5]\d$/.test(value);
}

export function formatTime(value: string): string {
  return isValidTime(value) ? value : '';
}

export function parseTime(text: string): string | null {
  const value = text.trim().toLowerCase();
  const match = /^(\d{1,2})\s*[:h.]\s*(\d{2})?$/.exec(value) ?? /^(\d{1,2})()$/.exec(value) ?? /^(\d{1,2})(\d{2})$/.exec(value);
  if (!match) return null;
  const h = Number(match[1]);
  const min = match[2] ? Number(match[2]) : 0;
  if (h > 23 || min > 59) return null;
  return `${pad(h)}:${pad(min)}`;
}

export function maskTime(text: string): string {
  const tokens = text.split(/\D+/).filter(Boolean);
  if (!tokens.length) return '';
  const hourLength = tokens.length === 1 && tokens[0]![0]! > '2' ? 1 : 2;
  const parts = [''];
  let index = 0;
  let done = false;
  tokens.forEach((token, t) => {
    for (const ch of token) {
      if (done) return;
      if (parts[index]!.length >= (index === 0 ? hourLength : 2)) {
        if (index === 1) {
          done = true;
          return;
        }
        index = 1;
        parts[1] = '';
      }
      parts[index] += ch;
    }
    if (t < tokens.length - 1 && index === 0) {
      index = 1;
      parts[1] = '';
    }
  });
  if (/\D$/.test(text) && index === 0 && parts[0]) parts.push('');
  return parts.join(':');
}
