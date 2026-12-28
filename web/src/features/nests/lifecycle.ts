import type { NestChick, NestVisit, NestDetailRecord, StatusEvent } from './types';

const ACTIONS: Record<string, string> = {
  suspected: 'Rechercher et localiser le nid',
  located: 'Poser une protection ou jalonner',
  marked: 'Installer la protection',
  protected: 'Contrôler régulièrement',
  fledged: 'Retirer l’enclos',
  fledged_cleared: 'Aucune action : saison terminée',
  failed_protected: 'Constater et noter la cause de l’échec',
  failed: 'Aucune action',
};

export function nextAction(status: string): string {
  return ACTIONS[status] ?? 'Aucune action';
}

export const FAILED_STATUSES = ['failed', 'failed_protected'];

export interface WingRow {
  age_days: number;
  [species: string]: number;
}

export interface ChickAge {
  age_days: number;
  birth_on: string | null;
}

export function chickAge(species: string, wingMm: number | null | undefined, ringedOn: string | null | undefined, table: WingRow[]): ChickAge | null {
  if (!wingMm || !ringedOn || !table.length) return null;
  if (!table.some((r) => typeof r[species] === 'number')) return null;
  let best: WingRow | null = null;
  let bestGap = Infinity;
  for (const row of [...table].sort((a, b) => a.age_days - b.age_days)) {
    const value = row[species];
    if (typeof value !== 'number') continue;
    const gap = Math.abs(value - wingMm);
    if (gap < bestGap) {
      best = row;
      bestGap = gap;
    }
  }
  if (!best || bestGap > 10) return null;
  return { age_days: best.age_days, birth_on: shiftDate(ringedOn, -best.age_days) };
}

export function shiftDate(date: string, days: number): string {
  const [y, m, d] = date.split('-').map(Number) as [number, number, number];
  const t = new Date(Date.UTC(y, m - 1, d + days));
  return t.toISOString().slice(0, 10);
}

export function countLabel(n: number, word: string): string {
  return `${n} ${word}${n > 1 ? 's' : ''}`;
}

export type TimelineTone = 'neutral' | 'info' | 'success' | 'warning' | 'danger';

export interface TimelineEvent {
  key: string;
  date: string;
  title: string;
  detail?: string;
  tone: TimelineTone;
  kind: string;
  visitId?: string;
}

const PRECISION: Record<string, string> = { exact: '', before: 'avant', after: 'après' };

const STATUS_TITLES: Record<string, string> = {
  suspected: 'Nid supposé',
  located: 'Nid localisé',
  marked: 'Jalonné',
  protected: 'Protégé',
  fledged: 'Jeunes à l’envol',
  fledged_cleared: 'Enclos retiré',
  failed_protected: 'Protégé en échec',
  failed: 'Nid en échec',
};

const RANK: Record<string, number> = { pair: 0, found: 1, first_visit: 2, status: 3, install: 4, laying: 5, visit: 6, fledging: 7, harvest: 8, remove: 9 };

function dayOf(value: string): string {
  return value.slice(0, 10);
}

export function buildTimeline(nest: Pick<NestDetailRecord, 'pair_found_on' | 'nest_found_on' | 'first_visit_on' | 'protection_installed_on' | 'protection_removed_on' | 'laying_estimated_on' | 'fledging_on' | 'harvest_on' | 'harvest_precision'> & { visits?: NestVisit[]; status_history?: StatusEvent[] }): TimelineEvent[] {
  const out: TimelineEvent[] = [];
  const add = (kind: string, date: string | null | undefined, title: string, extra: Partial<TimelineEvent> = {}) => {
    if (date) out.push({ key: `${kind}:${date}:${out.length}`, date, title, tone: 'neutral', kind, ...extra });
  };
  add('pair', nest.pair_found_on, 'Couple localisé', { tone: 'info' });
  add('found', nest.nest_found_on, 'Nid localisé', { tone: 'info' });
  add('first_visit', nest.first_visit_on, 'Première visite');
  add('install', nest.protection_installed_on, 'Pose de la protection', { tone: 'success' });
  add('laying', nest.laying_estimated_on, 'Ponte estimée', { detail: 'estimation' });
  add('fledging', nest.fledging_on, 'Envol', { tone: 'success' });
  const precision = PRECISION[nest.harvest_precision] ?? '';
  add('harvest', nest.harvest_on, 'Moisson', { detail: precision ? `date ${precision}` : undefined, tone: 'warning' });
  add('remove', nest.protection_removed_on, 'Dépose de la protection');
  for (const v of nest.visits ?? []) {
    const parts = [v.eggs_seen !== null && v.eggs_seen !== undefined ? countLabel(v.eggs_seen, 'œuf') : null, v.chicks_seen !== null && v.chicks_seen !== undefined ? countLabel(v.chicks_seen, 'poussin') : null].filter(Boolean);
    add('visit', v.visited_at, 'Visite', { detail: parts.join(', ') || undefined, visitId: v.id });
  }
  for (const e of nest.status_history ?? []) {
    add('status', e.changed_at, STATUS_TITLES[e.to_status] ?? e.to_status, { detail: e.note ?? undefined, tone: FAILED_STATUSES.includes(e.to_status) ? 'danger' : 'neutral' });
  }
  return out.sort((a, b) => dayOf(a.date).localeCompare(dayOf(b.date)) || (RANK[a.kind] ?? 0) - (RANK[b.kind] ?? 0) || a.date.localeCompare(b.date));
}

export interface NestWarning {
  field: string;
  message: string;
}

type WarnInput = Partial<Record<string, unknown>>;

const num = (v: unknown): number | null => (typeof v === 'number' ? v : null);

export function nestWarnings(nest: WarnInput): NestWarning[] {
  const out: NestWarning[] = [];
  const eggs = num(nest.eggs_count);
  const chicks = num(nest.chicks_max);
  const fledged = (num(nest.fledged_before_harvest) ?? 0) + (num(nest.fledged_after_harvest) ?? 0);
  if (eggs !== null && eggs > 8) out.push({ field: 'eggs_count', message: `${eggs} œufs : valeur inhabituelle` });
  if (chicks !== null && chicks > 8) out.push({ field: 'chicks_max', message: `${chicks} poussins : valeur inhabituelle` });
  if (eggs !== null && chicks !== null && chicks > eggs) out.push({ field: 'chicks_max', message: 'Plus de poussins que d’œufs' });
  if (chicks !== null && fledged > chicks) out.push({ field: 'fledged_before_harvest', message: 'Plus de jeunes à l’envol que de poussins' });
  const laying = typeof nest.laying_estimated_on === 'string' ? nest.laying_estimated_on : null;
  const harvest = typeof nest.harvest_on === 'string' ? nest.harvest_on : null;
  if (laying && harvest && harvest < laying) out.push({ field: 'harvest_on', message: 'Moisson avant la ponte estimée' });
  const installed = typeof nest.protection_installed_on === 'string' ? nest.protection_installed_on : null;
  const removed = typeof nest.protection_removed_on === 'string' ? nest.protection_removed_on : null;
  if (installed && removed && removed < installed) out.push({ field: 'protection_removed_on', message: 'Dépose avant la pose' });
  return out;
}

export function sortedVisits(visits: NestVisit[]): NestVisit[] {
  return [...visits].sort((a, b) => a.visited_at.localeCompare(b.visited_at));
}

export function sortedChicks(chicks: NestChick[]): NestChick[] {
  return [...chicks].sort((a, b) => (a.ring_number ?? '~').localeCompare(b.ring_number ?? '~') || a.created_at.localeCompare(b.created_at));
}
