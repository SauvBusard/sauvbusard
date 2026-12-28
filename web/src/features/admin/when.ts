import { formatDate, formatRelative, formatTime } from '../../lib/ui/format';

export function takenAt(value: string | number | Date): string {
  return `le ${formatDate(value)} à ${formatTime(value)}`;
}

export function shortAt(value: string | number | Date): string {
  return `${formatDate(value).slice(0, 5)} à ${formatTime(value)}`;
}

export function bytesOrDash(bytes: number | null | undefined, format: (b: number) => string): string {
  return bytes ? format(bytes) : '–';
}

export function sinceLabel(value: string | null | undefined, now: number = Date.now()): string {
  if (!value) return '–';
  const days = Math.abs((new Date(value).getTime() - now) / 86_400_000);
  if (days < 30) return formatRelative(value, now);
  const rtf = new Intl.RelativeTimeFormat('fr-FR', { numeric: 'auto' });
  const sign = new Date(value).getTime() < now ? -1 : 1;
  return days < 365 ? rtf.format(sign * Math.round(days / 30), 'month') : rtf.format(sign * Math.round(days / 365), 'year');
}
