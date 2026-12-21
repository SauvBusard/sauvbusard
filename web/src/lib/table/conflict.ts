import type { ColumnDef } from './types';

export function conflictLabels<R>(columns: ColumnDef<R>[]): Record<string, string> {
  const out: Record<string, string> = {};
  for (const c of columns) if (c.editor) out[c.editor.field] = c.label;
  return out;
}

export function conflictFormat<R>(columns: ColumnDef<R>[]): (field: string, value: unknown) => unknown {
  const byField = new Map(columns.filter((c) => c.editor).map((c) => [c.editor!.field, c.editor!]));
  return (field, value) => {
    if (value === null || value === undefined || value === '') return value;
    const label = byField.get(field)?.options?.().find((o) => o.value === String(value))?.label;
    return label ?? value;
  };
}
