import type { CellCommit } from '../../lib/table/types';
import { formatTime } from '../../lib/ui/format';
import { toast } from '../../lib/ui/toasts.svelte';
import { changeValue, inverse, rememberUndo, updateRecord, type EntityType } from './edit';

export interface Conflict {
  rows: { label: string; mine: string; theirs: string }[];
  at: string | null;
  who: string | null;
  keep: () => Promise<void>;
  take: () => Promise<void>;
}

interface Options<R> {
  type: EntityType;
  refresh: () => Promise<void> | void;
  optimistic?: (row: R, changes: Record<string, unknown>) => () => void;
  apply?: (row: R, record: Record<string, unknown>) => void;
}

export function createInlineEditor<R extends { id: string; updated_at: string }>(opts: Options<R>) {
  const state = $state<{ conflict: Conflict | null }>({ conflict: null });

  async function save(row: R, changes: Record<string, unknown>, ifMatch: string, label: string, fmt?: (field: string, value: unknown) => string): Promise<void> {
    const rollback = opts.optimistic?.(row, changes);
    const outcome = await updateRecord(opts.type, row.id, ifMatch, changes);
    if (outcome.ok) {
      const record = outcome.record ?? {};
      opts.apply?.(row, record);
      const fields = Object.keys(changes);
      const before = row as unknown as Record<string, unknown>;
      rememberUndo(`${label} modifié.`, async () => {
        const version = typeof record.updated_at === 'string' ? record.updated_at : ifMatch;
        const undone = await updateRecord(opts.type, row.id, version, inverse(before, fields));
        if (!undone.ok) toast(undone.message ?? 'Annulation impossible : la fiche a changé.', { tone: 'error' });
        await opts.refresh();
      });
      return;
    }
    rollback?.();
    if (outcome.stale) {
      const current = outcome.stale;
      state.conflict = {
        rows: Object.entries(changes).map(([field, mine]) => ({
          label: fmt ? label : field,
          mine: fmt ? fmt(field, mine) : String(mine ?? '—'),
          theirs: fmt ? fmt(field, current[field]) : String(current[field] ?? '—'),
        })),
        at: typeof current.updated_at === 'string' ? formatTime(current.updated_at) : null,
        who: null,
        keep: async () => {
          state.conflict = null;
          const version = typeof current.updated_at === 'string' ? current.updated_at : ifMatch;
          await save(row, changes, version, label, fmt);
        },
        take: async () => {
          state.conflict = null;
          opts.apply?.(row, current);
          await opts.refresh();
        },
      };
      return;
    }
    throw new Error(outcome.message ?? 'Modification refusée.');
  }

  return {
    get conflict() {
      return state.conflict;
    },
    closeConflict() {
      state.conflict = null;
    },
    async commit(c: CellCommit<R>): Promise<void> {
      const editor = c.column.editor;
      if (!editor) return;
      const value = changeValue(editor, c.raw, c.row);
      const fmt = (_field: string, v: unknown): string => {
        if (v === null || v === undefined || v === '') return '—';
        return editor.options?.().find((o) => o.value === String(v))?.label ?? String(v);
      };
      await save(c.row, { [editor.field]: value }, c.row.updated_at, c.column.label, fmt);
    },
    save,
  };
}
