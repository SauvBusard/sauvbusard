import { formatDate, formatDateTime, formatRelative } from '../ui/format';

export function describeEditor(updatedAt: string | null, pseudonym: string | null, now: number = Date.now()): string {
  const who = pseudonym ?? 'un autre utilisateur';
  const date = updatedAt ? new Date(updatedAt) : null;
  if (!date || Number.isNaN(date.getTime())) return `Dernière modification par ${who}.`;
  const relative = formatRelative(date, now);
  if (relative === formatDate(date)) return `Dernière modification par ${who} le ${formatDateTime(date)}.`;
  const spoken = relative === 'maintenant' ? 'à l’instant' : relative;
  return `Dernière modification par ${who} ${spoken} (${formatDateTime(date)}).`;
}
