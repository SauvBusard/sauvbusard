export const PENDING_WARN_DAYS = 7;

const DAY = 86_400_000;

export interface PendingAge {
  days: number;
  label: string;
  tone: 'neutral' | 'warning';
}

export function pendingAge(oldestPendingAt: string | null | undefined, now: number = Date.now()): PendingAge | null {
  const at = oldestPendingAt ? Date.parse(oldestPendingAt) : Number.NaN;
  if (Number.isNaN(at)) return null;
  const days = Math.max(0, Math.floor((now - at) / DAY));
  const label = days === 0 ? 'Le plus ancien attend depuis moins d’un jour' : days === 1 ? 'Le plus ancien attend depuis 1 jour' : `Le plus ancien attend depuis ${days} jours`;
  return { days, label, tone: days >= PENDING_WARN_DAYS ? 'warning' : 'neutral' };
}
