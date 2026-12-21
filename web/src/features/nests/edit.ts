import { mutate, type BatchResult } from '../../lib/data';
import { toast } from '../../lib/ui/toasts.svelte';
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
  return result.status === 412 || result.status === 409 || result.code === 'stale';
}

export function interpret(result: BatchResult | undefined): Outcome {
  if (!result) return { ok: false, message: 'Réponse vide du serveur.' };
  if (isStale(result)) return { ok: false, stale: result.record };
  if (result.status >= 200 && result.status < 300) return { ok: true, record: result.record };
  return { ok: false, message: MESSAGES[result.code ?? ''] ?? 'Modification refusée.' };
}

function failure(e: unknown): Outcome {
  if (e instanceof ApiError && e.status === 0) return { ok: false, message: 'Connexion impossible : modification annulée.' };
  return { ok: false, message: e instanceof ApiError ? (MESSAGES[e.code] ?? e.message) : 'Modification impossible.' };
}

export async function updateRecord(type: EntityType, id: string, ifMatch: string, changes: Record<string, unknown>): Promise<Outcome> {
  try {
    const [result] = await mutate([{ op: 'update', type, id, if_match: ifMatch, changes }]);
    return interpret(result);
  } catch (e) {
    return failure(e);
  }
}

export async function createRecord(type: EntityType, id: string, changes: Record<string, unknown>): Promise<Outcome> {
  try {
    const [result] = await mutate([{ op: 'create', type, id, changes }]);
    return interpret(result);
  } catch (e) {
    return failure(e);
  }
}

export async function deleteRecord(type: EntityType, id: string): Promise<Outcome> {
  try {
    const [result] = await mutate([{ op: 'delete', type, id }]);
    return interpret(result);
  } catch (e) {
    return failure(e);
  }
}

export async function restoreRecord(type: EntityType, id: string): Promise<Outcome> {
  try {
    const [result] = await mutate([{ op: 'restore', type, id }]);
    return interpret(result);
  } catch (e) {
    return failure(e);
  }
}

interface UndoEntry {
  run: () => Promise<void>;
}

let last: UndoEntry | null = null;

export function rememberUndo(label: string, run: () => Promise<void>): void {
  last = { run };
  toast(label, { undo: run });
}

export async function undoLast(): Promise<void> {
  const entry = last;
  last = null;
  await entry?.run();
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

export function undoKeydown(event: KeyboardEvent): void {
  if (!(event.ctrlKey || event.metaKey) || event.shiftKey || event.altKey || event.key.toLowerCase() !== 'z') return;
  const t = event.target;
  if (t instanceof HTMLElement && (t.isContentEditable || t instanceof HTMLTextAreaElement || (t instanceof HTMLInputElement && !['checkbox', 'radio', 'button'].includes(t.type)))) return;
  event.preventDefault();
  void undoLast();
}
