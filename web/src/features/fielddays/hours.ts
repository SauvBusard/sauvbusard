export const MAX_MINUTES = 1440;

export type HoursResult = { minutes: number | null; error?: string };

export function parseHours(text: string): HoursResult {
  const t = text.trim().replace(',', '.');
  if (t === '') return { minutes: null };
  if (!/^\d+(\.\d+)?$/.test(t)) return { minutes: null, error: 'Saisissez un nombre d’heures, par exemple 4,5.' };
  const minutes = Math.round(Number(t) * 60);
  if (minutes > MAX_MINUTES) return { minutes: null, error: 'Au plus 24 heures.' };
  return { minutes };
}

export function hoursText(minutes: number | null | undefined): string {
  if (minutes === null || minutes === undefined) return '';
  return String(Math.round((minutes / 60) * 100) / 100).replace('.', ',');
}
