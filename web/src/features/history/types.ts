import type { FieldChange, VersionedType } from './api';

export interface DiffTarget {
  type: VersionedType;
  id: string;
  from: number;
  to: number;
  current: number | null;
  preloaded?: FieldChange[];
}

export interface RevertTarget {
  type: VersionedType;
  id: string;
  version: number;
  current: number;
  label?: string;
}
