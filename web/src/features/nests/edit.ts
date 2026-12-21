import { mutate, type BatchResult } from '../../lib/data';
import { ApiError } from '../../lib/api';

export type EntityType = 'nest' | 'nest_visit' | 'nest_chick';

export interface Outcome {
  ok: boolean;
  record?: Record<string, unknown>;
  stale?: Record<string, unknown>;
  message?: string;
}

const MESSAGES: Record<string, string> = {
  forbidden: 'Vous n’avez pas le droit de modifier cet élément.',
  validation: 'Valeur refusée par le serveur.',
  invalid_transition: 'Cette transition n’est pas permise.',
  not_found: 'Élément introuvable.',
  rate_limited: 'Trop de modifications : patientez une minute.',
};

export function isStale(result: BatchResult): boolean {
  return result.status === 'stale';
}

export function interpret(result: BatchResult | undefined): Outcome {
  if (!result) return { ok: false, message: 'Réponse vide du serveur.' };
  if (isStale(result)) return { ok: false, stale: result.record };
  if (result.status === 'applied') return { ok: true, record: result.record };
  return { ok: false, message: MESSAGES[result.error?.code ?? result.status] ?? result.error?.detail ?? 'Modification refusée.' };
}

function failure(e: unknown): Outcome {
  if (e instanceof ApiError && e.status === 0) return { ok: false, message: 'Connexion impossible : modification annulée.' };
  return { ok: false, message: e instanceof ApiError ? (MESSAGES[e.code] ?? e.message) : 'Modification impossible.' };
}

const CREATED: Record<EntityType, string> = { nest: 'Nid créé', nest_visit: 'Visite ajoutée', nest_chick: 'Poussin ajouté' };
const DELETED: Record<EntityType, string> = { nest: 'Nid mis à la corbeille', nest_visit: 'Visite supprimée', nest_chick: 'Poussin supprimé' };
const RESTORED: Record<EntityType, string> = { nest: 'Nid restauré', nest_visit: 'Visite restaurée', nest_chick: 'Poussin restauré' };

export interface UpdateOptions {
  label?: string;
  previous?: Record<string, unknown>;
  labels?: Record<string, string>;
  format?: (field: string, value: unknown) => unknown;
}

export async function updateRecord(type: EntityType, id: string, ifMatch: string, changes: Record<string, unknown>, options: UpdateOptions = {}): Promise<Outcome> {
  const { label, previous, labels, format } = options;
  try {
    const [result] = await mutate([{ op: 'update', type, id, if_match: ifMatch, changes }], {
      label,
      labels,
      format,
      undo:
        label && previous
          ? (results) => {
              const version = results[0]?.record?.updated_at;
              return typeof version === 'string' ? [{ op: 'update', type, id, if_match: version, changes: inverse(previous, Object.keys(changes)) }] : [];
            }
          : undefined,
    });
    return interpret(result);
  } catch (e) {
    return failure(e);
  }
}

export async function createRecord(type: EntityType, id: string, changes: Record<string, unknown>): Promise<Outcome> {
  try {
    const [result] = await mutate([{ op: 'create', type, id, changes }], { label: CREATED[type], undo: [{ op: 'delete', type, id }] });
    return interpret(result);
  } catch (e) {
    return failure(e);
  }
}

export async function deleteRecord(type: EntityType, id: string): Promise<Outcome> {
  try {
    const [result] = await mutate([{ op: 'delete', type, id }], { label: DELETED[type], undo: [{ op: 'restore', type, id }] });
    return interpret(result);
  } catch (e) {
    return failure(e);
  }
}

export async function restoreRecord(type: EntityType, id: string): Promise<Outcome> {
  try {
    const [result] = await mutate([{ op: 'restore', type, id }], { label: RESTORED[type], undo: [{ op: 'delete', type, id }] });
    return interpret(result);
  } catch (e) {
    return failure(e);
  }
}

export function rememberUndo(_label: string, _run: () => Promise<void>): void {
  // Kept so existing callers still compile: delete/create/update already push their inverse on the Ctrl+Z stack.
}

export function undoKeydown(_event: KeyboardEvent): void {
  // Ctrl+Z is handled once, globally, by lib/data.
}

export function inverse(before: Record<string, unknown>, fields: string[]): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const f of fields) out[f] = before[f] ?? null;
  return out;
}

export function newId(): string {
  return crypto.randomUUID();
}

export function pickChanged(before: Record<string, unknown>, after: Record<string, unknown>): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(after)) if (JSON.stringify(before[k] ?? null) !== JSON.stringify(v ?? null)) out[k] = v;
  return out;
}

export function changeValue<R>(editor: import('../../lib/table/types').CellEditor<R>, raw: string, row: R): unknown {
  if (editor.toChange) return editor.toChange(raw, row);
  const text = raw.trim();
  if (editor.kind === 'integer') return text === '' ? null : Number(text);
  if (editor.kind === 'boolean') return text === 'true';
  return text === '' ? null : text;
}
