import { fieldMessage } from '../session/problem';
import type { Schema } from '../api/types';

export type BatchOperation = Omit<Schema<'BatchOperation'>, 'changes'> & { changes?: Record<string, unknown> };
export type BatchType = BatchOperation['type'];

export type BatchStatus = 'applied' | 'stale' | 'forbidden' | 'invalid' | 'not_found';

export interface BatchResult {
  index: number;
  id: string;
  status: BatchStatus;
  error?: { code: string; detail?: string; updated_by_pseudonym?: string | null };
  record?: Record<string, unknown>;
}

export type UndoSpec = BatchOperation[] | ((results: BatchResult[]) => BatchOperation[]);

export interface MutateOptions {
  undo?: UndoSpec;
  label?: string;
  optimistic?: () => () => void;
  labels?: Record<string, string>;
  format?: (field: string, value: unknown) => unknown;
}

export const BATCH_LIMIT = 200;
export const BATCH_WINDOW_MS = 25;
export const UNDO_DEPTH = 20;

function pseudonymOf(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value : null;
}

export interface ConflictRow {
  field: string;
  label: string;
  mine: unknown;
  theirs: unknown;
}

export interface Conflict {
  id: number;
  title: string;
  updatedAt: string | null;
  updatedBy: string | null;
  rows: ConflictRow[];
  keepMine(): Promise<void>;
  takeTheirs(): void;
}

export interface UndoEntry {
  id: number;
  label: string;
  operations: BatchOperation[];
}

export interface MutatorDeps {
  send(operations: BatchOperation[]): Promise<BatchResult[]>;
  invalidate(collection: string): Promise<void>;
  schedule(fn: () => void, ms: number): unknown;
  isOnline(): boolean;
  offlineError(): Error;
  notifySuccess(label: string, undo: (() => void) | null): void;
  notifyFailure(message: string): void;
  onChange(): void;
}

const COLLECTIONS: Record<BatchType, string[]> = {
  observation: ['observations', 'media', 'trash'],
  nest: ['nests', 'trash'],
  nest_visit: ['nests', 'nest_visits', 'trash'],
  nest_chick: ['nests', 'nest_chicks', 'trash'],
  photo: ['photos', 'media', 'observations', 'nests', 'trash'],
  video: ['videos', 'media', 'observations', 'nests', 'trash'],
};

export function collectionsOf(operations: BatchOperation[]): string[] {
  return [...new Set(operations.flatMap((o) => COLLECTIONS[o.type]))];
}

export function sameValue(a: unknown, b: unknown): boolean {
  return JSON.stringify(a ?? null) === JSON.stringify(b ?? null);
}

export function conflictRows(
  changes: Record<string, unknown>,
  record: Record<string, unknown>,
  labels: Record<string, string> = {},
  format?: (field: string, value: unknown) => unknown,
): ConflictRow[] {
  const show = (field: string, value: unknown) => (format ? format(field, value) : value);
  return Object.keys(changes)
    .filter((field) => !sameValue(changes[field], record[field]))
    .map((field) => ({ field, label: labels[field] ?? field, mine: show(field, changes[field]), theirs: show(field, record[field]) }));
}

const FAILURE: Record<Exclude<BatchStatus, 'applied' | 'stale'>, string> = {
  forbidden: 'Modification non autorisée.',
  invalid: 'Valeur refusée par le serveur.',
  not_found: 'Élément introuvable : il a peut-être été supprimé.',
};

export const MFA_REQUIRED =
  'Double authentification requise : activez-la dans Compte > Sécurité (ou reconnectez-vous avec votre code) pour agir sur le contenu des autres membres.';

export function describeFailure(result: BatchResult): string {
  if (result.status === 'applied' || result.status === 'stale') return '';
  if (result.error?.code === 'mfa_enrolment_required') return MFA_REQUIRED;
  return result.error?.detail ? fieldMessage(result.error.detail) : FAILURE[result.status];
}

export function inverseOf(
  operation: BatchOperation,
  previous: Record<string, unknown> | undefined,
  result: BatchResult | undefined,
): BatchOperation | null {
  switch (operation.op) {
    case 'update': {
      if (!previous || !operation.changes) return null;
      const reverted: Record<string, unknown> = {};
      for (const field of Object.keys(operation.changes)) reverted[field] = previous[field] ?? null;
      const version = result?.record?.updated_at;
      return typeof version === 'string' ? { op: 'update', type: operation.type, id: operation.id, if_match: version, changes: reverted } : null;
    }
    case 'delete':
      return { op: 'restore', type: operation.type, id: operation.id };
    case 'restore':
      return { op: 'delete', type: operation.type, id: operation.id };
    case 'create':
      return { op: 'delete', type: operation.type, id: operation.id };
    default:
      return null;
  }
}

interface Pending {
  operations: BatchOperation[];
  resolve(results: BatchResult[]): void;
  reject(error: unknown): void;
}

export class Mutator {
  private queue: Pending[] = [];
  private scheduled = false;
  private sequence = 0;
  private stack: UndoEntry[] = [];
  private conflictList: Conflict[] = [];

  constructor(private readonly deps: MutatorDeps) {}

  get undoStack(): readonly UndoEntry[] {
    return this.stack;
  }

  get conflicts(): readonly Conflict[] {
    return this.conflictList;
  }

  reset(): void {
    this.stack = [];
    this.conflictList = [];
    this.queue = [];
    this.deps.onChange();
  }

  mutate(operations: BatchOperation[], options: MutateOptions = {}): Promise<BatchResult[]> {
    if (!this.deps.isOnline()) return Promise.reject(this.deps.offlineError());
    const rollback = options.optimistic?.();
    return this.enqueue(operations).then(
      async (results) => {
        const failed = results.some((r) => r.status !== 'applied');
        if (failed) rollback?.();
        await Promise.all(collectionsOf(operations).map((c) => this.deps.invalidate(c)));
        this.afterResults(operations, results, options);
        return results;
      },
      async (error) => {
        rollback?.();
        await Promise.all(collectionsOf(operations).map((c) => this.deps.invalidate(c)));
        throw error;
      },
    );
  }

  private afterResults(operations: BatchOperation[], results: BatchResult[], options: MutateOptions): void {
    const failures = results.filter((r) => r.status !== 'applied' && r.status !== 'stale');
    for (const failure of failures) this.deps.notifyFailure(describeFailure(failure));
    for (const result of results) {
      const operation = operations[result.index];
      if (result.status === 'stale' && operation) this.addConflict(operation, result, options);
    }
    const applied = results.filter((r) => r.status === 'applied');
    if (applied.length === 0 || !options.undo) {
      if (applied.length > 0 && options.label) this.deps.notifySuccess(options.label, null);
      return;
    }
    const inverse = typeof options.undo === 'function' ? options.undo(results) : applied.length === results.length ? options.undo : [];
    if (inverse.length === 0) {
      if (options.label) this.deps.notifySuccess(options.label, null);
      return;
    }
    const entry: UndoEntry = { id: ++this.sequence, label: options.label ?? 'Modification', operations: inverse };
    this.stack = [...this.stack, entry].slice(-UNDO_DEPTH);
    this.deps.onChange();
    if (options.label) this.deps.notifySuccess(options.label, () => void this.undoEntry(entry.id));
  }

  private addConflict(operation: BatchOperation, result: BatchResult, options: MutateOptions): void {
    const record = result.record ?? {};
    const version = typeof record.updated_at === 'string' ? record.updated_at : null;
    const conflict: Conflict = {
      id: ++this.sequence,
      title: options.label ?? 'Modification',
      updatedAt: version,
      updatedBy: pseudonymOf(result.error?.updated_by_pseudonym ?? record.updated_by_pseudonym),
      rows: conflictRows(operation.changes ?? {}, record, options.labels, options.format),
      keepMine: async () => {
        this.removeConflict(conflict.id);
        if (version) await this.mutate([{ ...operation, if_match: version }], { label: options.label, labels: options.labels, format: options.format });
      },
      takeTheirs: () => {
        this.removeConflict(conflict.id);
        void Promise.all(collectionsOf([operation]).map((c) => this.deps.invalidate(c)));
      },
    };
    this.conflictList = [...this.conflictList, conflict];
    this.deps.onChange();
  }

  reportStale(input: { title: string; mine: Record<string, unknown>; record: Record<string, unknown> | null; labels?: Record<string, string>; format?: (field: string, value: unknown) => unknown; updatedAt?: string | null; updatedBy?: string | null; keepMine(version: string): Promise<void>; takeTheirs?(): void }): void {
    const version = typeof input.record?.updated_at === 'string' ? input.record.updated_at : null;
    const conflict: Conflict = {
      id: ++this.sequence,
      title: input.title,
      updatedAt: input.updatedAt ?? version,
      updatedBy: pseudonymOf(input.updatedBy ?? input.record?.updated_by_pseudonym),
      rows: conflictRows(input.mine, input.record ?? {}, input.labels, input.format),
      keepMine: async () => {
        this.removeConflict(conflict.id);
        if (version) await input.keepMine(version);
      },
      takeTheirs: () => {
        this.removeConflict(conflict.id);
        input.takeTheirs?.();
      },
    };
    this.conflictList = [...this.conflictList, conflict];
    this.deps.onChange();
  }

  private removeConflict(id: number): void {
    this.conflictList = this.conflictList.filter((c) => c.id !== id);
    this.deps.onChange();
  }

  async undo(): Promise<boolean> {
    const top = this.stack[this.stack.length - 1];
    if (!top) return false;
    await this.undoEntry(top.id);
    return true;
  }

  private async undoEntry(id: number): Promise<void> {
    const entry = this.stack.find((e) => e.id === id);
    if (!entry) return;
    this.stack = this.stack.filter((e) => e.id !== id);
    this.deps.onChange();
    try {
      await this.mutate(entry.operations, { label: `Annulé : ${entry.label}` });
    } catch (e) {
      this.deps.notifyFailure(e instanceof Error ? e.message : 'Annulation impossible.');
    }
  }

  private enqueue(operations: BatchOperation[]): Promise<BatchResult[]> {
    return new Promise((resolve, reject) => {
      this.queue.push({ operations, resolve, reject });
      if (this.scheduled) return;
      this.scheduled = true;
      this.deps.schedule(() => void this.flush(), BATCH_WINDOW_MS);
    });
  }

  private async flush(): Promise<void> {
    const batch = this.queue;
    this.queue = [];
    this.scheduled = false;
    const operations = batch.flatMap((p) => p.operations);
    const results: BatchResult[] = [];
    let failure: unknown = null;
    let failedAt = operations.length;
    for (let start = 0; start < operations.length; start += BATCH_LIMIT) {
      const chunk = operations.slice(start, start + BATCH_LIMIT);
      try {
        const chunkResults = await this.deps.send(chunk);
        chunkResults.forEach((r, i) => results.push({ ...r, index: start + i }));
      } catch (e) {
        failure = e;
        failedAt = start;
        break;
      }
    }
    let offset = 0;
    for (const pending of batch) {
      const end = offset + pending.operations.length;
      if (failure !== null && end > failedAt) pending.reject(failure);
      else pending.resolve(results.slice(offset, end).map((r, i) => ({ ...r, index: i })));
      offset = end;
    }
  }
}
