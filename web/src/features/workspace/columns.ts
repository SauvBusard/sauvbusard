import { NEST_STATUS_NAMES, SPECIES_NAMES } from '../../lib/map/labels';
import { formatDate } from '../../lib/ui/format';
import { SEX_NAMES, type Kind, type WsRow } from './model';

export interface Column {
  id: string;
  label: string;
  width: number;
  flex?: boolean;
  align?: 'end';
  mono?: boolean;
  value(row: WsRow): string | number | null;
  text(row: WsRow): string;
}

const dayMonth = new Intl.DateTimeFormat('fr-FR', { timeZone: 'Europe/Paris', day: '2-digit', month: '2-digit' });
const hourMin = new Intl.DateTimeFormat('fr-FR', { timeZone: 'Europe/Paris', hour: '2-digit', minute: '2-digit' });
const parisYear = new Intl.DateTimeFormat('fr-FR', { timeZone: 'Europe/Paris', year: 'numeric' });

export function shortDate(iso: string, withTime: boolean, now: number = Date.now()): string {
  if (!iso) return '–';
  if (/^\d{4}-\d{2}-\d{2}$/.test(iso)) return formatDate(iso);
  const d = new Date(iso);
  if (parisYear.format(d) !== parisYear.format(new Date(now))) return formatDate(d);
  return withTime ? `${dayMonth.format(d)} ${hourMin.format(d)}` : dayMonth.format(d);
}

const score = new Intl.NumberFormat('fr-FR', { minimumFractionDigits: 2, maximumFractionDigits: 2 });

const dash = (v: string | number | null | undefined) => (v === null || v === undefined || v === '' ? '–' : String(v));

const OBSERVATION_COLUMNS: Column[] = [
  { id: 'observed_at', label: 'Date', width: 104, mono: true, value: (r) => r.date, text: (r) => shortDate(r.date, true) },
  { id: 'species', label: 'Espèce', width: 150, flex: true, value: (r) => SPECIES_NAMES[r.species] ?? r.species, text: (r) => SPECIES_NAMES[r.species] ?? r.species },
  { id: 'sex', label: 'Sexe', width: 84, value: (r) => (r.sex ? (SEX_NAMES[r.sex] ?? r.sex) : null), text: (r) => dash(r.sex ? (SEX_NAMES[r.sex] ?? r.sex) : null) },
  { id: 'breeding_index', label: 'Indice', width: 56, align: 'end', value: (r) => r.breeding, text: (r) => dash(r.breeding) },
  { id: 'count', label: 'Eff.', width: 48, align: 'end', value: (r) => r.count, text: (r) => dash(r.count) },
  { id: 'departement', label: 'Dép.', width: 52, value: (r) => r.departement, text: (r) => dash(r.departement) },
  { id: 'author', label: 'Auteur', width: 110, flex: true, value: (r) => r.author, text: (r) => r.author },
  { id: 'score', label: 'Score', width: 56, align: 'end', value: (r) => r.score, text: (r) => (r.score === null ? '–' : score.format(r.score)) },
  { id: 'media', label: 'Médias', width: 64, align: 'end', value: (r) => r.media, text: (r) => (r.media ? String(r.media) : '–') },
];

const NEST_COLUMNS: Column[] = [
  { id: 'national_code', label: 'Code', width: 112, mono: true, value: (r) => r.nationalCode ?? r.localCode, text: (r) => dash(r.nationalCode ?? r.localCode) },
  { id: 'species', label: 'Espèce', width: 150, flex: true, value: (r) => SPECIES_NAMES[r.species] ?? r.species, text: (r) => SPECIES_NAMES[r.species] ?? r.species },
  { id: 'status', label: 'Statut', width: 168, value: (r) => NEST_STATUS_NAMES[r.status ?? ''] ?? r.status, text: (r) => NEST_STATUS_NAMES[r.status ?? ''] ?? dash(r.status) },
  { id: 'lieu_dit', label: 'Lieu-dit', width: 140, flex: true, value: (r) => r.lieuDit, text: (r) => dash(r.lieuDit) },
  { id: 'departement', label: 'Dép.', width: 52, value: (r) => r.departement, text: (r) => dash(r.departement) },
  { id: 'fledged_total', label: 'Envols', width: 64, align: 'end', value: (r) => r.fledged, text: (r) => dash(r.fledged) },
  { id: 'updated_at', label: 'MAJ', width: 88, mono: true, value: (r) => r.updatedAt, text: (r) => shortDate(r.updatedAt, false) },
];

export function columnsFor(kind: Kind): Column[] {
  return kind === 'observation' ? OBSERVATION_COLUMNS : NEST_COLUMNS;
}

export interface SortKey {
  id: string;
  desc: boolean;
}

export function parseSort(text: string | null, columns: Column[]): SortKey[] {
  if (!text) return [];
  return text
    .split(',')
    .map((t) => ({ id: t.replace(/^-/, ''), desc: t.startsWith('-') }))
    .filter((k) => columns.some((c) => c.id === k.id));
}

export function formatSort(keys: SortKey[]): string | null {
  return keys.length ? keys.map((k) => `${k.desc ? '-' : ''}${k.id}`).join(',') : null;
}

export function defaultSort(kind: Kind): SortKey[] {
  return [{ id: kind === 'observation' ? 'observed_at' : 'updated_at', desc: true }];
}

export function nextSort(current: SortKey[], id: string, additive: boolean): SortKey[] {
  const existing = current.find((k) => k.id === id);
  const next = !existing ? { id, desc: false } : !existing.desc ? { id, desc: true } : null;
  if (!additive) return next ? [next] : [];
  const rest = current.filter((k) => k.id !== id);
  return next ? [...rest, next] : rest;
}

const collator = new Intl.Collator('fr', { numeric: true, sensitivity: 'base' });

export function sortRows(rows: WsRow[], keys: SortKey[], columns: Column[]): WsRow[] {
  if (keys.length === 0) return rows;
  const cols = keys.map((k) => ({ ...k, col: columns.find((c) => c.id === k.id)! }));
  return [...rows].sort((a, b) => {
    for (const { col, desc } of cols) {
      const x = col.value(a);
      const y = col.value(b);
      if (x === y) continue;
      if (x === null) return 1;
      if (y === null) return -1;
      const c = typeof x === 'number' && typeof y === 'number' ? x - y : collator.compare(String(x), String(y));
      if (c !== 0) return desc ? -c : c;
    }
    return a.id < b.id ? -1 : 1;
  });
}

export function csvName(kind: Kind, date: Date = new Date()): string {
  const day = new Intl.DateTimeFormat('fr-CA', { timeZone: 'Europe/Paris' }).format(date);
  return `sauvbusard-${kind === 'nest' ? 'nids' : 'observations'}-${day}.csv`;
}

export function csvRows(rows: WsRow[], columns: Column[]): { header: string[]; body: (string | number)[][] } {
  return {
    header: ['id', ...columns.map((c) => c.label)],
    body: rows.map((r) => [
      r.id,
      ...columns.map((c) => {
        if (c.id === 'observed_at') return r.date.slice(0, 10);
        if (c.id === 'updated_at') return r.updatedAt.slice(0, 10);
        const v = c.value(r);
        return typeof v === 'number' ? v : c.text(r) === '–' ? '' : c.text(r);
      }),
    ]),
  };
}
