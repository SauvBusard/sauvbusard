import type { Snippet } from 'svelte';

export type Align = 'start' | 'end';

export interface SortKey {
  key: string;
  desc: boolean;
}

export type EditorKind = 'select' | 'integer' | 'text' | 'date' | 'boolean';

export interface CellEditor<R> {
  kind: EditorKind;
  field: string;
  options?: () => { value: string; label: string }[];
  min?: number;
  max?: number;
  maxLength?: number;
  nullable?: boolean;
  canEdit: (row: R) => boolean;
  initial?: (row: R) => string;
  validate?: (raw: string, row: R) => string | null;
  toChange?: (raw: string, row: R) => unknown;
}

export interface ColumnDef<R> {
  key: string;
  label: string;
  width: number;
  minWidth?: number;
  align?: Align;
  mono?: boolean;
  defaultVisible: boolean;
  priority?: number;
  serverSort?: string;
  searchable?: boolean;
  exportable?: boolean;
  unit?: string;
  tip?: string;
  value: (row: R) => string | number | null;
  text: (row: R) => string;
  csv?: (row: R) => string;
  rich?: boolean;
  editor?: CellEditor<R>;
}

export type Density = 'compact' | 'standard' | 'comfortable';

export const DENSITY_METRICS: Record<Density, { row: number; header: number; font: number; pad: number }> = {
  compact: { row: 28, header: 32, font: 12, pad: 8 },
  standard: { row: 32, header: 36, font: 13, pad: 10 },
  comfortable: { row: 40, header: 40, font: 14, pad: 12 },
};

export interface CellCommit<R> {
  row: R;
  column: ColumnDef<R>;
  raw: string;
}

export interface OpenRequest {
  id: string;
  full: boolean;
}

export type CellSnippet<R> = Snippet<[R, ColumnDef<R>]>;

export interface ListKind {
  kind: 'observations' | 'nests';
}
