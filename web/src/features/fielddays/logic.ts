import { formatInt, formatNumber } from '../../lib/ui/format';
import type { FieldDay, FieldDayMode, StatsRow } from './api';

export const MODE_LABELS: Record<FieldDayMode, string> = {
  car: 'Voiture',
  bike: 'Vélo',
  foot: 'À pied',
  carpool_passenger: 'Covoiturage (passager)',
};

export const MODES = Object.keys(MODE_LABELS) as FieldDayMode[];

export const PASSENGER_HELP = 'Les kilomètres d’un passager ne comptent pas dans les totaux : le conducteur les déclare.';
export const COMMUNE_HELP = 'Seule la commune est enregistrée, jamais votre adresse. Elle sert à estimer vos kilomètres.';

export const plural = (n: number, one: string, many: string) => `${formatInt(n)} ${n === 1 ? one : many}`;

export const hoursLabel = (minutes: number) => formatNumber(minutes / 60, 1);

export function seasonLine(year: number, t: { days: number; km: number; minutes: number }): string {
  return `${year} : ${plural(t.days, 'journée', 'journées')} · ${formatInt(t.km)} km · ${hoursLabel(t.minutes)} h`;
}

export const duplicateMessage = (date: string) => `Vous avez déjà une journée le ${date}.`;

export const effortTitle = 'Effort de terrain (bilan Mission rapaces)';

export function dayCount(day: FieldDay): string {
  return day.mode === 'carpool_passenger' ? `0 km compté sur ${day.km}` : `${day.km} km`;
}

export function rowTotals(row: StatsRow): string[] {
  return [
    formatInt(row.days),
    formatInt(row.km),
    formatNumber(row.hours, 1),
    formatNumber(row.days_8h, 1),
    formatInt(row.volunteers),
    formatInt(row.employees),
    formatInt(row.volunteer_days),
    formatInt(row.employee_days),
  ];
}

export function yearsFrom(current: number, rows: { year: number | null }[]): number[] {
  const set = new Set<number>([current]);
  for (const r of rows) if (r.year) set.add(r.year);
  return [...set].sort((a, b) => b - a);
}
