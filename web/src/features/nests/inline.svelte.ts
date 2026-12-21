import { conflictFormat, conflictLabels } from '../../lib/table/conflict';
import type { CellCommit } from '../../lib/table/types';
import { changeValue, updateRecord, type EntityType } from './edit';

interface Options<R> {
  type: EntityType;
  optimistic?: (row: R, changes: Record<string, unknown>) => () => void;
  apply?: (row: R, record: Record<string, unknown>) => void;
}

export interface SaveOptions {
  label: string;
  labels?: Record<string, string>;
  format?: (field: string, value: unknown) => unknown;
}

export function createInlineEditor<R extends { id: string; updated_at: string }>(opts: Options<R>) {
  async function save(row: R, changes: Record<string, unknown>, ifMatch: string, options: SaveOptions): Promise<boolean> {
    const rollback = opts.optimistic?.(row, changes);
    const outcome = await updateRecord(opts.type, row.id, ifMatch, changes, { ...options, previous: row as unknown as Record<string, unknown> });
    if (outcome.ok) {
      opts.apply?.(row, outcome.record ?? {});
      return true;
    }
    rollback?.();
    if (outcome.stale) return false;
    throw new Error(outcome.message ?? 'Modification refusée.');
  }

  return {
    save,
    async commit(c: CellCommit<R>): Promise<void> {
      const editor = c.column.editor;
      if (!editor) return;
      const value = changeValue(editor, c.raw, c.row);
      await save(c.row, { [editor.field]: value }, c.row.updated_at, {
        label: `${c.column.label} modifié`,
        labels: conflictLabels([c.column]),
        format: conflictFormat([c.column]),
      });
    },
  };
}
