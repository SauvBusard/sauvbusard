import { fieldLabel } from '../glossary';
import type { BatchOperation, BatchResult, BatchStatus } from '../data';
import type { Schema } from '../api/types';
import { fullReference } from './reference.svelte';

export interface BulkRow {
  id: string;
  updated_at: string;
  author_id: string | null;
  sector_id: string | null;
  status?: string;
  [field: string]: unknown;
}

export type BulkKind = 'observations' | 'nests';
export type BulkType = 'observation' | 'nest';

export const BATCH_LIMIT = 200;

export type FieldKind = 'select' | 'integer' | 'boolean';

export interface BatchField {
  key: string;
  label: string;
  kind: FieldKind;
  min?: number;
  max?: number;
  options?: () => { value: string; label: string }[];
}

const refOptions = (pick: (r: NonNullable<typeof fullReference.value>) => { code: string; label_fr: string }[]) => () =>
  (fullReference.value ? pick(fullReference.value) : []).map((c) => ({ value: c.code, label: c.label_fr }));

export const BATCH_FIELDS: Record<BulkKind, BatchField[]> = {
  observations: [
    { key: 'species', label: 'Espèce', kind: 'select', options: refOptions((r) => r.species.map((s) => ({ code: s.code, label_fr: s.label_fr }))) },
    { key: 'sex', label: 'Sexe', kind: 'select', options: refOptions((r) => r.sexes) },
    {
      key: 'breeding_index',
      label: 'Comportement',
      kind: 'select',
      options: () => (fullReference.value?.breeding_indices ?? []).map((b) => ({ value: String(b.code), label: `${b.label_fr} · ${b.code}` })),
    },
    { key: 'melanistic', label: fieldLabel('melanistic'), kind: 'boolean' },
    { key: 'count', label: 'Effectif', kind: 'integer', min: 1, max: 999 },
  ],
  nests: [
    { key: 'habitat', label: fieldLabel('habitat'), kind: 'select', options: refOptions((r) => r.habitats) },
    { key: 'protection_method', label: fieldLabel('protection_method'), kind: 'select', options: refOptions((r) => r.protection_methods) },
    { key: 'farmer_agreement', label: 'Accord de l’agriculteur', kind: 'select', options: refOptions((r) => r.farmer_agreements) },
    { key: 'stakes', label: fieldLabel('stakes'), kind: 'boolean' },
  ],
};

export function typeOf(kind: BulkKind): BulkType {
  return kind === 'observations' ? 'observation' : 'nest';
}

export function nounOf(kind: BulkKind, count: number): string {
  if (kind === 'observations') return count === 1 ? 'observation' : 'observations';
  return count === 1 ? 'nid' : 'nids';
}

export function trashedLabel(kind: BulkKind, count: number): string {
  if (kind === 'observations') return count === 1 ? 'mise à la corbeille' : 'mises à la corbeille';
  return 'mis à la corbeille';
}

export function restoreHint(kind: BulkKind, count: number): string {
  if (count > 1) return 'les restaurer';
  return kind === 'observations' ? 'la restaurer' : 'le restaurer';
}

export function chunk<T>(items: T[], size = BATCH_LIMIT): T[][] {
  const out: T[][] = [];
  for (let i = 0; i < items.length; i += size) out.push(items.slice(i, i + size));
  return out;
}

export function trashOps(type: BulkType, ids: string[]): BatchOperation[] {
  return ids.map((id) => ({ op: 'delete', type, id }));
}

export function restoreOps(type: BulkType, ids: string[]): BatchOperation[] {
  return ids.map((id) => ({ op: 'restore', type, id }));
}

export function fieldChangeOps(type: BulkType, rows: BulkRow[], field: string, value: unknown): BatchOperation[] {
  return rows.map((r) => ({ op: 'update', type, id: r.id, if_match: r.updated_at, changes: { [field]: value } }));
}

export function transitionOps(ids: string[], toStatus: Schema<'NestStatus'>, note: string | null): BatchOperation[] {
  return ids.map((id) => ({ op: 'transition', type: 'nest', id, to_status: toStatus, note: note || null }));
}

export function undoTrash(type: BulkType, ids: string[]): BatchOperation[] {
  return restoreOps(type, ids);
}

export function undoFieldChange(type: BulkType, rows: BulkRow[], field: string, results: BatchResult[]): BatchOperation[] {
  const byId = new Map(rows.map((r) => [r.id, r]));
  const ops: BatchOperation[] = [];
  for (const res of results) {
    const row = byId.get(res.id);
    const version = res.record?.updated_at;
    if (!row || res.status !== 'applied' || typeof version !== 'string') continue;
    ops.push({ op: 'update', type, id: row.id, if_match: version, changes: { [field]: row[field] ?? null } });
  }
  return ops;
}

export function undoTransition(rows: BulkRow[], results: BatchResult[]): BatchOperation[] {
  const byId = new Map(rows.map((r) => [r.id, r]));
  const ops: BatchOperation[] = [];
  for (const res of results) {
    const previous = byId.get(res.id)?.status;
    if (res.status !== 'applied' || !previous) continue;
    ops.push({ op: 'transition', type: 'nest', id: res.id, to_status: previous as Schema<'NestStatus'>, note: null });
  }
  return ops;
}

export interface Failure {
  id: string;
  status: BatchStatus;
  code: string;
}

export function summarise(results: BatchResult[]): { ok: number; failures: Failure[] } {
  const failures: Failure[] = [];
  let ok = 0;
  for (const r of results) {
    if (r.status === 'applied') ok++;
    else failures.push({ id: r.id, status: r.status, code: r.status === 'invalid' ? (r.error?.code ?? 'validation') : r.status });
  }
  return { ok, failures };
}

export function failureMessage(code: string): string {
  const map: Record<string, string> = {
    stale: 'modifié entre-temps sur un autre appareil',
    forbidden: 'action non permise',
    not_found: 'introuvable',
    validation: 'valeur refusée',
    invalid_transition: 'transition non permise',
    rate_limited: 'trop de requêtes, réessayez dans une minute',
  };
  return map[code] ?? 'échec';
}

export function parseValue(field: BatchField, raw: string): { value: unknown; error: string | null } {
  if (field.kind === 'boolean') return { value: raw === 'true', error: raw === '' ? 'Choisissez une valeur' : null };
  if (raw === '') return { value: null, error: 'Choisissez une valeur' };
  if (field.kind === 'integer') {
    const n = Number(raw);
    if (!Number.isInteger(n)) return { value: null, error: 'Saisissez un nombre entier' };
    if (field.min !== undefined && n < field.min) return { value: null, error: `Au moins ${field.min}` };
    if (field.max !== undefined && n > field.max) return { value: null, error: `Au plus ${field.max}` };
    return { value: n, error: null };
  }
  if (field.key === 'breeding_index') return { value: Number(raw), error: null };
  return { value: raw, error: null };
}

export function displayValue(field: BatchField, value: unknown): string {
  if (value === null || value === undefined || value === '') return '–';
  if (field.kind === 'boolean') return value ? 'Oui' : 'Non';
  if (field.kind === 'select') return field.options?.().find((o) => o.value === String(value))?.label ?? String(value);
  return String(value);
}

export function previewText(kind: BulkKind, rows: BulkRow[], field: BatchField, to: unknown): string {
  const count = rows.length;
  const distinct = [...new Set(rows.map((r) => JSON.stringify(r[field.key] ?? null)))];
  const from =
    distinct.length === 1 ? displayValue(field, JSON.parse(distinct[0]!)) : `${distinct.length} valeurs différentes`;
  const verb = count === 1 ? 'passera' : 'passeront';
  return `${count} ${nounOf(kind, count)} ${verb} de ${from} à ${displayValue(field, to)}`;
}

export function commonTransitions(per: string[][]): string[] {
  if (!per.length) return [];
  return per[0]!.filter((s) => per.every((list) => list.includes(s)));
}
